BEGIN;

-- Tests for CA-1645: project_contacts, the people an estimate of a project can
-- be prepared for or sent to. Covers the shape, the one-contact-per-email
-- index, the checks, the updated_at trigger, the cascade with the project, the
-- publication membership the sync stream depends on, and the RLS rules, which
-- follow cost_items: read with get_cost_estimations, add and change with
-- edit_cost_estimation, no delete.

SELECT plan(19);

SELECT has_table('public', 'project_contacts', 'project_contacts table should exist');
SELECT col_is_pk('public', 'project_contacts', 'id', 'id is the primary key');
SELECT col_is_fk('public', 'project_contacts', 'project_id', 'project_id is a FK to projects');

SELECT ok(
  EXISTS (SELECT 1 FROM pg_publication_tables
            WHERE pubname = 'powersync'
              AND schemaname = 'public'
              AND tablename = 'project_contacts'),
  'project_contacts is in the powersync publication'
);

-- ============================================================
-- Fixtures: two projects
-- ============================================================

DO $$
DECLARE
  v_role_id uuid := '55555555-5555-5555-5555-555555555555';
  v_user_id uuid := '11111111-1111-1111-1111-111111111111';
  v_credential_id uuid := '22222222-2222-2222-2222-222222222222';
BEGIN
  INSERT INTO professional_roles (id, name) VALUES (v_role_id, 'Contacts Test Role');
  INSERT INTO auth.users (
    "instance_id", "id", "aud", "role", "email", "encrypted_password", "email_confirmed_at",
    "raw_app_meta_data", "raw_user_meta_data", "created_at", "updated_at",
    "confirmation_token", "recovery_token", "email_change_token_new", "email_change"
  ) VALUES (
    '00000000-0000-0000-0000-000000000000', v_credential_id, 'authenticated', 'authenticated',
    'contacts_test@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
    '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', ''
  );
  INSERT INTO users (id, credential_id, email, first_name, last_name, professional_role, created_at, user_status, user_preferences, country_code)
    VALUES (v_user_id, v_credential_id, 'contacts_test@example.com', 'Contacts', 'Test', v_role_id, now(), 'active', '{}', '+1');
  INSERT INTO projects (id, project_name, creator_user_id, created_at, updated_at, project_status)
    VALUES
      ('33333333-3333-3333-3333-333333333333', 'Contacts Project', v_user_id, now(), now(), 'active'),
      ('33333333-3333-3333-3333-333333333344', 'Other Project', v_user_id, now(), now(), 'active');
  INSERT INTO project_contacts (id, project_id, name, email, created_at, updated_at)
    VALUES ('c0000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333344',
            'Other Person', 'other@example.com', '2026-01-01', '2026-01-01');
END $$;

-- ============================================================
-- An editor of the first project
-- ============================================================

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "22222222-2222-2222-2222-222222222222",
  "app_metadata": {
    "internal_user_id": "11111111-1111-1111-1111-111111111111",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations", "edit_cost_estimation"]
    }
  }
}', true);

SELECT lives_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email, created_at, updated_at)
     VALUES ('c0000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333',
             'Judy Smith', 'Judy@example.com', '2026-01-01', '2026-01-01') $$,
  'An editor can add a contact'
);

SELECT throws_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email)
     VALUES ('c0000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333',
             'Judy Two', 'judy@EXAMPLE.com') $$,
  '23505', NULL,
  'One email on one project is refused twice, whatever its case'
);

SELECT lives_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, role, email, created_at)
     VALUES ('c0000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333',
             'Judy S', 'Owner', 'judy@example.com', '2030-01-01')
     ON CONFLICT (id) DO UPDATE SET name = excluded.name, role = excluded.role,
       created_at = excluded.created_at $$,
  'The same contact uploaded by a second phone updates the row'
);

SELECT results_eq(
  $$ SELECT name, role, updated_at > '2026-01-01' FROM project_contacts
     WHERE id = 'c0000000-0000-0000-0000-000000000002' $$,
  $$ VALUES ('Judy S'::text, 'Owner'::text, true) $$,
  'The last upload gives the name and role, and the server stamps updated_at'
);

SELECT is(
  (SELECT created_at FROM project_contacts WHERE id = 'c0000000-0000-0000-0000-000000000002'),
  '2026-01-01 00:00:00+00'::timestamptz,
  'A later upload keeps the first created_at'
);

SELECT throws_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email)
     VALUES (gen_random_uuid(), '33333333-3333-3333-3333-333333333333', '', 'a@example.com') $$,
  '23514', NULL, 'An empty name is refused'
);

SELECT throws_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email)
     VALUES (gen_random_uuid(), '33333333-3333-3333-3333-333333333333', 'A', ' a@example.com') $$,
  '23514', NULL, 'An email with a space at its end is refused'
);

SELECT throws_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email)
     VALUES (gen_random_uuid(), '33333333-3333-3333-3333-333333333333', 'A', repeat('a', 255)) $$,
  '23514', NULL, 'An email over 254 characters is refused'
);

SELECT is_empty(
  $$ SELECT 1 FROM project_contacts WHERE project_id = '33333333-3333-3333-3333-333333333344' $$,
  'An editor of one project cannot read the contacts of another'
);

SELECT throws_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email)
     VALUES (gen_random_uuid(), '33333333-3333-3333-3333-333333333344', 'A', 'a@example.com') $$,
  '42501', NULL, 'An editor of one project cannot add a contact to another'
);

DELETE FROM project_contacts WHERE id = 'c0000000-0000-0000-0000-000000000002';

SELECT isnt_empty(
  $$ SELECT 1 FROM project_contacts WHERE id = 'c0000000-0000-0000-0000-000000000002' $$,
  'A signed-in user cannot delete a contact'
);

-- ============================================================
-- A viewer of the first project
-- ============================================================

SELECT set_config('request.jwt.claims', '{
  "sub": "22222222-2222-2222-2222-222222222222",
  "app_metadata": {
    "internal_user_id": "11111111-1111-1111-1111-111111111111",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations"]
    }
  }
}', true);

SELECT isnt_empty(
  $$ SELECT 1 FROM project_contacts WHERE id = 'c0000000-0000-0000-0000-000000000002' $$,
  'A viewer can read a contact'
);

SELECT throws_ok(
  $$ INSERT INTO project_contacts (id, project_id, name, email)
     VALUES (gen_random_uuid(), '33333333-3333-3333-3333-333333333333', 'A', 'a@example.com') $$,
  '42501', NULL, 'A viewer cannot add a contact'
);

UPDATE project_contacts SET name = 'Changed' WHERE id = 'c0000000-0000-0000-0000-000000000002';

SELECT is(
  (SELECT name FROM project_contacts WHERE id = 'c0000000-0000-0000-0000-000000000002'),
  'Judy S',
  'A viewer cannot change a contact'
);

-- ============================================================
-- The project's deletion takes its contacts
-- ============================================================

RESET ROLE;

DELETE FROM projects WHERE id = '33333333-3333-3333-3333-333333333344';

SELECT is_empty(
  $$ SELECT 1 FROM project_contacts WHERE id = 'c0000000-0000-0000-0000-000000000001' $$,
  'Deleting a project removes its contacts'
);

SELECT * FROM finish();
ROLLBACK;
