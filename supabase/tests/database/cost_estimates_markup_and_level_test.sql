begin;
select plan(22);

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

-- CA-1503: the detail level and the Show/Hide switch live on the estimate.
SELECT has_column('public', 'cost_estimates', 'detail_level', 'cost_estimates.detail_level column exists');
SELECT col_is_null('public', 'cost_estimates', 'detail_level', 'detail_level is nullable: no saved level');
SELECT col_not_null('public', 'cost_estimates', 'show_markup', 'show_markup is NOT NULL');
SELECT col_default_is('public', 'cost_estimates', 'show_markup', 'false', 'show_markup starts off');

SELECT is(
  (SELECT detail_level::text FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  NULL,
  'a new estimate has no saved detail level'
);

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
  $$ UPDATE cost_estimates
       SET markup_type = 'granular',
           material_markup_value_type = 'percentage', material_markup_value = 20,
           labor_markup_value_type = 'amount', labor_markup_value = 200,
           equipment_markup_value_type = 'percentage', equipment_markup_value = 10,
           overall_markup_value_type = 'amount', overall_markup_value = 500,
           detail_level = 'quantities',
           show_markup = true
     WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a member with edit_cost_estimation can save the markup, the level and the switch'
);

RESET ROLE;

SELECT results_eq(
  $$ SELECT markup_type::text, material_markup_value, labor_markup_value_type::text, labor_markup_value,
            equipment_markup_value, overall_markup_value_type::text, overall_markup_value,
            detail_level::text, show_markup
       FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  $$ VALUES ('granular'::text, 20.0000::numeric, 'amount'::text, 200.0000::numeric,
             10.0000::numeric, 'amount'::text, 500.0000::numeric, 'quantities'::text, true) $$,
  'the saved markup, level and switch are stored as written'
);

SELECT is(
  (SELECT markup_type::text FROM cost_estimates WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  'overall',
  'changing one estimate changes no other estimate'
);

SELECT is(
  (SELECT count(*)::int FROM cost_estimate_logs WHERE estimate_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' AND activity::text <> 'cost_estimation_created'),
  0,
  'a markup, level or switch change writes no activity log row'
);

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

SELECT throws_ok(
  $$ UPDATE cost_estimates SET detail_level = 'everything' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '22P02',
  NULL,
  'a detail level outside detailed, summary and quantities is refused'
);

SELECT throws_ok(
  $$ UPDATE cost_estimates SET total_cost = 1.00 WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  '42501',
  'Immutable columns on cost_estimates cannot be updated',
  'total_cost stays immutable for a client'
);

SELECT lives_ok(
  $$ UPDATE cost_estimates SET detail_level = NULL WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'a saved level can be cleared'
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

UPDATE cost_estimates SET show_markup = false, detail_level = 'detailed' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

RESET ROLE;

SELECT results_eq(
  $$ SELECT show_markup, detail_level::text FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  $$ VALUES (true, NULL::text) $$,
  'a viewer without edit_cost_estimation cannot change the level or the switch'
);

-- updated_at: a level or switch tap leaves it, a markup edit moves it.
UPDATE cost_estimates SET updated_at = '2020-01-01T00:00:00Z' WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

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

UPDATE cost_estimates SET detail_level = 'summary', show_markup = true WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

RESET ROLE;

SELECT is(
  (SELECT updated_at FROM cost_estimates WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'a level or switch change leaves updated_at as it was'
);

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

UPDATE cost_estimates SET overall_markup_value_type = 'percentage', overall_markup_value = 15 WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

RESET ROLE;

SELECT isnt(
  (SELECT updated_at FROM cost_estimates WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'a markup change moves updated_at'
);

-- A locked estimate refuses a markup change but keeps its level and switch savable.
UPDATE cost_estimates SET is_locked = true WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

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

SELECT throws_ok(
  $$ UPDATE cost_estimates SET overall_markup_value = 20 WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' $$,
  '42501',
  'Locked estimate: markup cannot be changed',
  'a locked estimate refuses a markup change'
);

SELECT lives_ok(
  $$ UPDATE cost_estimates SET detail_level = 'quantities', show_markup = false WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' $$,
  'a locked estimate still lets its level and switch be saved'
);

RESET ROLE;

UPDATE cost_estimates SET updated_at = '2020-01-01T00:00:00Z' WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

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

UPDATE cost_estimates SET detail_level = 'quantities', show_markup = false WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';

RESET ROLE;

SELECT is(
  (SELECT updated_at FROM cost_estimates WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'writing the same level and switch again leaves updated_at as it was'
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "22222222-2222-2222-2222-222222222222",
  "app_metadata": {
    "internal_user_id": "11111111-1111-1111-1111-111111111111",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations", "edit_cost_estimation", "lock_cost_estimation"]
    }
  }
}', true);

SELECT throws_ok(
  $$ UPDATE cost_estimates SET is_locked = false, overall_markup_value = 30 WHERE id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' $$,
  '42501',
  'Locked estimate: markup cannot be changed',
  'unlocking and changing the markup in one update is refused'
);

RESET ROLE;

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

UPDATE cost_estimates SET estimate_name = 'Renamed Again', detail_level = 'detailed' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

RESET ROLE;

SELECT isnt(
  (SELECT updated_at FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'a level change together with a rename still moves updated_at'
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "22222222-2222-2222-2222-222222222222",
  "app_metadata": {
    "internal_user_id": "11111111-1111-1111-1111-111111111111",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations", "edit_cost_estimation", "lock_cost_estimation"]
    }
  }
}', true);

SELECT lives_ok(
  $$ UPDATE cost_estimates SET is_locked = true, overall_markup_value = 77 WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
  'locking and changing the markup in one update is allowed, because the estimate was unlocked'
);

RESET ROLE;

UPDATE cost_estimates SET updated_at = '2020-01-01T00:00:00Z' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{
  "sub": "22222222-2222-2222-2222-222222222222",
  "app_metadata": {
    "internal_user_id": "11111111-1111-1111-1111-111111111111",
    "projects": {
      "33333333-3333-3333-3333-333333333333": ["get_cost_estimations", "edit_cost_estimation", "lock_cost_estimation"]
    }
  }
}', true);

UPDATE cost_estimates SET is_locked = false, detail_level = 'summary' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

RESET ROLE;

SELECT isnt(
  (SELECT updated_at FROM cost_estimates WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  '2020-01-01T00:00:00Z'::timestamptz,
  'a lock change together with a level change moves updated_at'
);

select * from finish();
rollback;
