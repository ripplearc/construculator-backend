begin;
select plan(10);

DO $$
DECLARE
  v_user_id uuid := '11111111-1111-1111-1111-111111111111';
  v_credential_id uuid := '22222222-2222-2222-2222-222222222222';
  v_user2_id uuid := '88888888-8888-8888-8888-888888888888';
  v_credential2_id uuid := '99999999-9999-9999-9999-999999999999';
  v_project_id uuid := '33333333-3333-3333-3333-333333333333';
  v_prof_role_id uuid := '55555555-5555-5555-5555-555555555555';
  v_admin_role_id uuid := '66666666-6666-6666-6666-666666666666';
  v_collab_role_id uuid := '77777777-7777-7777-7777-777777777777';
  v_user3_id uuid := 'cccccccc-cccc-cccc-cccc-cccccccccccc';
  v_credential3_id uuid := 'dddddddd-dddd-dddd-dddd-dddddddddddd';
  v_viewer_role_id uuid := 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee';
  v_estimate_id uuid := 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
BEGIN
  INSERT INTO professional_roles (id, name) VALUES (v_prof_role_id, 'Test Role');

  -- CA-995: users.credential_id now FKs to auth.users(id), so a real auth
  -- account has to exist before it can be referenced below.
  INSERT INTO auth.users (
    "instance_id", "id", "aud", "role", "email", "encrypted_password", "email_confirmed_at",
    "raw_app_meta_data", "raw_user_meta_data", "created_at", "updated_at",
    "confirmation_token", "recovery_token", "email_change_token_new", "email_change"
  ) VALUES
    ('00000000-0000-0000-0000-000000000000', v_credential_id, 'authenticated', 'authenticated',
     'admin_markup@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
     '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', ''),
    ('00000000-0000-0000-0000-000000000000', v_credential2_id, 'authenticated', 'authenticated',
     'collab_markup@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
     '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', ''),
    ('00000000-0000-0000-0000-000000000000', v_credential3_id, 'authenticated', 'authenticated',
     'viewer_markup@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
     '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', '');

  INSERT INTO users (id, credential_id, email, first_name, last_name, professional_role, created_at, user_status, user_preferences, country_code)
    VALUES (v_user_id, v_credential_id, 'admin_markup@example.com', 'Admin', 'User', v_prof_role_id, now(), 'active', '{}', '+1');
  INSERT INTO users (id, credential_id, email, first_name, last_name, professional_role, created_at, user_status, user_preferences, country_code)
    VALUES (v_user2_id, v_credential2_id, 'collab_markup@example.com', 'Collab', 'User', v_prof_role_id, now(), 'active', '{}', '+1');

  INSERT INTO projects (id, project_name, creator_user_id, created_at, updated_at, project_status)
    VALUES (v_project_id, 'Guard Test Project', v_user_id, now(), now(), 'active');

  INSERT INTO users (id, credential_id, email, first_name, last_name, professional_role, created_at, user_status, user_preferences, country_code)
    VALUES (v_user3_id, v_credential3_id, 'viewer_markup@example.com', 'Viewer', 'User', v_prof_role_id, now(), 'active', '{}', '+1');

  INSERT INTO roles (id, role_name, level, context_type) VALUES (v_admin_role_id, 'TestAdmin', 4, 'project');
  INSERT INTO roles (id, role_name, level, context_type) VALUES (v_collab_role_id, 'TestCollab', 2, 'project');
  INSERT INTO roles (id, role_name, level, context_type) VALUES (v_viewer_role_id, 'TestViewer', 1, 'project');

  INSERT INTO role_permissions (role_id, permission_id)
    SELECT v_admin_role_id, id FROM permissions WHERE permission_key IN ('get_cost_estimations', 'edit_cost_estimation', 'lock_cost_estimation');
  INSERT INTO role_permissions (role_id, permission_id)
    SELECT v_collab_role_id, id FROM permissions WHERE permission_key IN ('get_cost_estimations', 'edit_cost_estimation');
  INSERT INTO role_permissions (role_id, permission_id)
    SELECT v_viewer_role_id, id FROM permissions WHERE permission_key IN ('get_cost_estimations');

  INSERT INTO project_members (project_id, user_id, role_id, membership_status, joined_at)
    VALUES (v_project_id, v_user_id, v_admin_role_id, 'joined', now());
  INSERT INTO project_members (project_id, user_id, role_id, membership_status, joined_at)
    VALUES (v_project_id, v_user2_id, v_collab_role_id, 'joined', now());
  INSERT INTO project_members (project_id, user_id, role_id, membership_status, joined_at)
    VALUES (v_project_id, v_user3_id, v_viewer_role_id, 'joined', now());

  INSERT INTO cost_estimates (id, project_id, estimate_name, creator_user_id, markup_type, total_cost, is_locked)
    VALUES (v_estimate_id, v_project_id, 'Test Estimate', v_user_id, 'overall', 500000.00, false);
END $$;

INSERT INTO cost_estimates (id, project_id, estimate_name, creator_user_id, markup_type, total_cost)
  VALUES ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '33333333-3333-3333-3333-333333333333', 'Other Estimate', '11111111-1111-1111-1111-111111111111', 'overall', 100.00);

-- CA-1647: the estimate keeps its own copy of the company name.
SELECT col_is_null('public', 'cost_estimates', 'company_name', 'company_name is nullable: no name');

UPDATE cost_estimates SET updated_at = '2020-01-01T00:00:00Z' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "99999999-9999-9999-9999-999999999999",
  "app_metadata": {
    "internal_user_id": "88888888-8888-8888-8888-888888888888",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations", "edit_cost_estimation"]
    }
  }
}', true);

SELECT lives_ok(
  $$ UPDATE cost_estimates SET company_name = 'Rivera Drywall' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a member with edit_cost_estimation can save the name'
);

SELECT throws_ok(
  $$ UPDATE cost_estimates SET company_name = ' Rivera ' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '23514',
  NULL,
  'a name with spaces at its ends is refused'
);

SELECT throws_ok(
  $$ UPDATE cost_estimates SET company_name = '' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '23514',
  NULL,
  'an empty name is refused, no name is NULL'
);

SELECT lives_ok(
  $$ UPDATE cost_estimates SET company_name = repeat('a', 500) WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a name of 500 characters is kept'
);

SELECT throws_ok(
  $$ UPDATE cost_estimates SET company_name = repeat('a', 501) WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '23514',
  NULL,
  'a name over 500 characters is refused'
);

RESET ROLE;

SELECT is(
  (SELECT updated_at FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'a change to only the name keeps updated_at'
);

SET LOCAL ROLE authenticated;
UPDATE cost_estimates SET company_name = 'Reyes Build', estimate_name = 'Renamed Estimate' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
RESET ROLE;

SELECT isnt(
  (SELECT updated_at FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'a rename with a new name still moves updated_at'
);

UPDATE cost_estimates SET is_locked = true, company_name = 'Rivera Drywall' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "99999999-9999-9999-9999-999999999999",
  "app_metadata": {
    "internal_user_id": "88888888-8888-8888-8888-888888888888",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations", "edit_cost_estimation"]
    }
  }
}', true);

SELECT lives_ok(
  $$ UPDATE cost_estimates SET company_name = 'Rivera Drywall & Finish' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a locked estimate accepts a new name'
);

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "dddddddd-dddd-dddd-dddd-dddddddddddd",
  "app_metadata": {
    "internal_user_id": "cccccccc-cccc-cccc-cccc-cccccccccccc",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations"]
    }
  }
}', true);

UPDATE cost_estimates SET company_name = 'Reyes Build' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

RESET ROLE;

SELECT is(
  (SELECT company_name FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  'Rivera Drywall & Finish',
  'a viewer without edit_cost_estimation cannot change the name'
);

SELECT * FROM finish();
ROLLBACK;
