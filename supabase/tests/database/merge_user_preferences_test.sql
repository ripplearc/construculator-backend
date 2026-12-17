BEGIN;

-- Tests for CA-1224: merge_user_preferences() sets one key of the caller's
-- users.user_preferences, keeps the other keys, and touches only the caller's
-- own row.

SELECT plan(20);

INSERT INTO professional_roles (id, name)
VALUES ('aaaaaaaa-0000-0000-0000-000000000003', 'Merge Preferences Test Role');

INSERT INTO auth.users (
  "instance_id", "id", "aud", "role", "email", "encrypted_password", "email_confirmed_at",
  "raw_app_meta_data", "raw_user_meta_data", "created_at", "updated_at",
  "confirmation_token", "recovery_token", "email_change_token_new", "email_change"
) VALUES
  ('00000000-0000-0000-0000-000000000000', 'dddddddd-0000-0000-0000-000000000011', 'authenticated', 'authenticated',
   'mia@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
   '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', 'dddddddd-0000-0000-0000-000000000012', 'authenticated', 'authenticated',
   'noel@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
   '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', 'dddddddd-0000-0000-0000-000000000013', 'authenticated', 'authenticated',
   'olga@example.com', extensions.crypt('test-fixture-password', extensions.gen_salt('bf')), now(),
   '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', '');

-- Olga has an auth account but no profile row.
INSERT INTO public.users (id, credential_id, email, first_name, last_name, professional_role, user_preferences)
VALUES
  ('eeeeeeee-0000-0000-0000-000000000011', 'dddddddd-0000-0000-0000-000000000011',
   'mia@example.com', 'Mia', 'Test', 'aaaaaaaa-0000-0000-0000-000000000003',
   '{"theme": "dark", "language": "en", "calculator": {"angle_unit": "degrees"}}'),
  ('eeeeeeee-0000-0000-0000-000000000012', 'dddddddd-0000-0000-0000-000000000012',
   'noel@example.com', 'Noel', 'Test', 'aaaaaaaa-0000-0000-0000-000000000003',
   '{"theme": "light"}');

-- ============================================================
-- Shape and privileges
-- ============================================================

SELECT has_function('public', 'merge_user_preferences', ARRAY['text', 'jsonb'], 'merge_user_preferences(text, jsonb) exists');

SELECT is(
  (SELECT prosecdef FROM pg_proc WHERE proname = 'merge_user_preferences' AND pronamespace = 'public'::regnamespace),
  false,
  'It runs as the caller (SECURITY INVOKER), so RLS limits it to the caller''s own row'
);

SELECT is(
  has_function_privilege('anon', 'public.merge_user_preferences(text, jsonb)', 'EXECUTE'),
  false,
  'anon cannot execute it'
);

SELECT is(
  has_function_privilege('authenticated', 'public.merge_user_preferences(text, jsonb)', 'EXECUTE'),
  true,
  'authenticated can execute it'
);

-- ============================================================
-- Merging as Mia
-- ============================================================

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub": "dddddddd-0000-0000-0000-000000000011", "role": "authenticated"}', true);

SELECT is(
  (SELECT user_preferences -> 'calculator' FROM public.merge_user_preferences('calculator', '{"angle_unit": "radians"}')),
  '{"angle_unit": "radians"}'::jsonb,
  'The returned row carries the merged key'
);

SELECT is(
  (SELECT user_preferences - 'calculator' FROM public.users WHERE id = 'eeeeeeee-0000-0000-0000-000000000011'),
  '{"theme": "dark", "language": "en"}'::jsonb,
  'The other keys are kept'
);

SELECT is(
  (SELECT user_preferences -> 'calculator' FROM public.users WHERE id = 'eeeeeeee-0000-0000-0000-000000000011'),
  '{"angle_unit": "radians"}'::jsonb,
  'The merged key is stored, replacing the old value whole'
);

-- A key another device changed after this phone last read the profile is not
-- written back: the call carries only the calculator value.
RESET ROLE;
UPDATE public.users
SET user_preferences = user_preferences || '{"theme": "light"}'
WHERE id = 'eeeeeeee-0000-0000-0000-000000000011';
SET LOCAL ROLE authenticated;

SELECT public.merge_user_preferences('calculator', '{"angle_unit": "degrees"}');

SELECT is(
  (SELECT user_preferences ->> 'theme' FROM public.users WHERE id = 'eeeeeeee-0000-0000-0000-000000000011'),
  'light',
  'A key changed elsewhere since the last read is not written back'
);

SELECT is(
  (SELECT user_preferences -> 'seeds' FROM public.merge_user_preferences('seeds', '{"a": 1}')),
  '{"a": 1}'::jsonb,
  'A key that is not there yet is added'
);

-- ============================================================
-- Refusals
-- ============================================================

SELECT throws_ok(
  $$SELECT public.merge_user_preferences('', '{"a": 1}')$$,
  '22023',
  'merge_user_preferences: key must not be empty',
  'An empty key is refused'
);

SELECT throws_ok(
  $$SELECT public.merge_user_preferences('   ', '{"a": 1}')$$,
  '22023',
  'merge_user_preferences: key must not be empty',
  'A blank key is refused'
);

SELECT throws_ok(
  $$SELECT public.merge_user_preferences(NULL, '{"a": 1}')$$,
  '22023',
  'merge_user_preferences: key must not be empty',
  'A NULL key is refused'
);

SELECT throws_ok(
  $$SELECT public.merge_user_preferences('calculator', NULL)$$,
  '22023',
  'merge_user_preferences: value must not be NULL',
  'A NULL value is refused'
);

SELECT throws_ok(
  $$SELECT public.merge_user_preferences('calculator', 'null'::jsonb)$$,
  '22023',
  'merge_user_preferences: value must not be NULL',
  'A JSON null value is refused'
);

SELECT throws_ok(
  $$SELECT public.merge_user_preferences(' calculator', '{"a": 1}')$$,
  '22023',
  'merge_user_preferences: key must not start or end with a space',
  'A key with a space at the start is refused'
);

-- Noel's stored preferences are made an array by hand, since nothing writes one.
RESET ROLE;
UPDATE public.users SET user_preferences = '[]'::jsonb
WHERE id = 'eeeeeeee-0000-0000-0000-000000000012';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub": "dddddddd-0000-0000-0000-000000000012", "role": "authenticated"}', true);

SELECT throws_ok(
  $$SELECT public.merge_user_preferences('calculator', '{"a": 1}')$$,
  '22023',
  'merge_user_preferences: stored preferences must be an object',
  'A stored value that is not an object is refused'
);

RESET ROLE;
UPDATE public.users SET user_preferences = '{"theme": "light"}'::jsonb
WHERE id = 'eeeeeeee-0000-0000-0000-000000000012';
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub": "dddddddd-0000-0000-0000-000000000011", "role": "authenticated"}', true);

-- ============================================================
-- Other users' rows
-- ============================================================

RESET ROLE;

SELECT is(
  (SELECT user_preferences FROM public.users WHERE id = 'eeeeeeee-0000-0000-0000-000000000012'),
  '{"theme": "light"}'::jsonb,
  'Noel''s row is unchanged by Mia''s merges'
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub": "dddddddd-0000-0000-0000-000000000013", "role": "authenticated"}', true);

SELECT is(
  (SELECT count(*) FROM public.merge_user_preferences('calculator', '{"angle_unit": "radians"}')),
  0::bigint,
  'A caller with no profile gets no row back'
);

RESET ROLE;

SELECT is(
  (SELECT count(*) FROM public.users WHERE user_preferences -> 'calculator' = '{"angle_unit": "radians"}'::jsonb),
  0::bigint,
  'A caller with no profile changes no other row'
);

-- ============================================================
-- Anonymous callers
-- ============================================================

SET LOCAL ROLE anon;

SELECT throws_ok(
  $$SELECT public.merge_user_preferences('calculator', '{"angle_unit": "radians"}')$$,
  '42501',
  NULL,
  'anon is refused'
);

RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
