begin;
select plan(11);

DO $$
DECLARE
  v_role_id uuid := '55555555-5555-5555-5555-555555555555';
BEGIN
  INSERT INTO professional_roles (id, name) VALUES (v_role_id, 'Test Role');
  INSERT INTO companies (id, name, email, phone) VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Own Company', 'own@example.com', 'own-phone'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Other Company', 'other@example.com', 'other-phone');
  INSERT INTO auth.users (
    "instance_id", "id", "aud", "role", "email", "encrypted_password", "email_confirmed_at",
    "raw_app_meta_data", "raw_user_meta_data", "created_at", "updated_at",
    "confirmation_token", "recovery_token", "email_change_token_new", "email_change"
  ) VALUES
    ('00000000-0000-0000-0000-000000000000', '22222222-2222-2222-2222-222222222222', 'authenticated', 'authenticated',
     'member_letterhead@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
     '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', '');
  INSERT INTO users (id, credential_id, email, first_name, last_name, professional_role, created_at, user_status, user_preferences, country_code)
    VALUES ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', 'member_letterhead@example.com', 'Member', 'User', v_role_id, now(), 'active', '{}', '+1');
  INSERT INTO company_users (company_id, user_id, role_id)
    VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111',
      (SELECT id FROM roles WHERE context_type = 'project' LIMIT 1));
END $$;

SELECT col_is_null('public', 'companies', 'letterhead_name', 'letterhead_name is nullable: no chosen name');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "22222222-2222-2222-2222-222222222222",
  "app_metadata": { "internal_user_id": "11111111-1111-1111-1111-111111111111" }
}', true);

SELECT results_eq(
  $$ SELECT id FROM companies WHERE id IN ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb') $$,
  $$ VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid) $$,
  'a member reads their own company only'
);

SELECT lives_ok(
  $$ UPDATE companies SET letterhead_name = 'Rivera Drywall' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a member saves the name of their own company'
);

UPDATE companies SET letterhead_name = 'Taken Over' WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

SELECT throws_ok(
  $$ UPDATE companies SET name = 'Renamed' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '42501',
  NULL,
  'a member cannot change any other column'
);

SELECT throws_ok(
  $$ UPDATE companies SET letterhead_name = ' Rivera ' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '23514',
  NULL,
  'a name with spaces at its ends is refused'
);

SELECT throws_ok(
  $$ UPDATE companies SET letterhead_name = '' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '23514',
  NULL,
  'an empty name is refused, no name is NULL'
);

SELECT lives_ok(
  $$ UPDATE companies SET letterhead_name = repeat('a', 500) WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a name of 500 characters is kept'
);

SELECT throws_ok(
  $$ UPDATE companies SET letterhead_name = repeat('a', 501) WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '23514',
  NULL,
  'a name over 500 characters is refused'
);

SELECT lives_ok(
  $$ UPDATE companies SET letterhead_name = NULL WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'the name can be removed'
);

RESET ROLE;

SELECT is(
  (SELECT letterhead_name FROM companies WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  NULL,
  'a member cannot change another company'
);

SELECT is(
  (SELECT count(*)::int FROM pg_publication_tables WHERE pubname = 'powersync' AND tablename = 'companies'),
  1,
  'companies is in the PowerSync publication'
);

select * from finish();
rollback;
