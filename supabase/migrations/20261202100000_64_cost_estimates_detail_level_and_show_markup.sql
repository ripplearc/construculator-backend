-- CA-1503: Save the markup, the detail level and the Show/Hide switch on the estimate.
--
-- CUJ 7 Preview must reopen the same way on any phone, so the estimate itself
-- holds three things:
--   * the markup (the existing markup_type and *_markup_value* columns),
--   * the detail level of its document (detail_level, new),
--   * whether the markup is shown as its own line (show_markup, new).
--
-- detail_level is nullable: NULL means the estimate has no saved level, and the
-- phone then opens it at the last level used on that phone. The first estimate
-- ever opens on Summary.
-- show_markup is NOT NULL and starts false (markup inside the prices), for a
-- percentage and for a $ amount alike.
--
-- The update guard (check_cost_estimate_update_permissions, last written by
-- 20260313081705) listed the markup columns as immutable, so a phone saving a
-- markup change was refused with 42501 on upload. They are removed from the
-- immutable list here. Two rules are new in the guard:
--   * a locked estimate refuses a markup change (42501). The level and the
--     switch only change how the document looks, so they stay savable.
--   * an update that changes at most detail_level or show_markup, even to the
--     value they already have, leaves updated_at as it was, so "recently
--     updated" is moved by real edits, not by opening the document at a level.
--     Any other update still sets updated_at.
-- Everything else in the guard is unchanged: the new columns need only
-- edit_cost_estimation, which the update policy already requires.
--
-- The activity log trigger fires only on a rename or a lock change, so a
-- markup, level or switch change writes no log row.
--
-- Written by hand: config.toml declares schema_paths = [], so the CLI has no
-- declared schema to diff against. The schemas/ files are updated alongside.
--
-- Deploy order: this migration first, then the PowerSync sync-config.yaml, then
-- an app build that writes detail_level or show_markup. A write the server
-- refuses with 42501 is dropped by the phone's uploader with no message to the
-- user (CA-660). Any other refusal, such as a missing column, is retried and
-- blocks that phone's upload queue (CA-1451), so the app must not ship ahead of
-- this migration.
--
-- Rollback (manual; Supabase migrations are append-only): recreate the guard
-- from 20260313081705, then
--   ALTER TABLE public.cost_estimates
--     DROP COLUMN detail_level,
--     DROP COLUMN show_markup;
--   DROP TYPE public.estimate_detail_level_enum;
--
-- https://ripplearc.youtrack.cloud/issue/CA-1503

CREATE TYPE "public"."estimate_detail_level_enum" AS ENUM (
    'detailed',
    'summary',
    'quantities'
);

ALTER TYPE "public"."estimate_detail_level_enum" OWNER TO "postgres";

ALTER TABLE "public"."cost_estimates"
    ADD COLUMN "detail_level" "public"."estimate_detail_level_enum",
    ADD COLUMN "show_markup" boolean DEFAULT false NOT NULL;

CREATE OR REPLACE FUNCTION "public"."check_cost_estimate_update_permissions"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
DECLARE
  delete_changed boolean;
  lock_changed boolean;
  immutable_changed boolean;
  markup_changed boolean;
  view_settings_only boolean;
BEGIN
  IF current_user IS DISTINCT FROM 'authenticated' THEN
    RETURN NEW;
  END IF;

  delete_changed := (OLD.deleted_at IS DISTINCT FROM NEW.deleted_at)
    OR (NEW.deleted_at IS NOT NULL);
  lock_changed := (OLD.is_locked IS DISTINCT FROM NEW.is_locked);

  immutable_changed := ROW(
    OLD.id,
    OLD.project_id,
    OLD.creator_user_id,
    OLD.locked_by_user_id,
    OLD.locked_at,
    OLD.total_cost,
    OLD.created_at
  ) IS DISTINCT FROM ROW(
    NEW.id,
    NEW.project_id,
    NEW.creator_user_id,
    NEW.locked_by_user_id,
    NEW.locked_at,
    NEW.total_cost,
    NEW.created_at
  );

  IF immutable_changed THEN
    RAISE EXCEPTION 'Immutable columns on cost_estimates cannot be updated'
      USING ERRCODE = '42501';
  END IF;

  markup_changed := ROW(
    OLD.markup_type,
    OLD.overall_markup_value_type,
    OLD.overall_markup_value,
    OLD.material_markup_value_type,
    OLD.material_markup_value,
    OLD.labor_markup_value_type,
    OLD.labor_markup_value,
    OLD.equipment_markup_value_type,
    OLD.equipment_markup_value
  ) IS DISTINCT FROM ROW(
    NEW.markup_type,
    NEW.overall_markup_value_type,
    NEW.overall_markup_value,
    NEW.material_markup_value_type,
    NEW.material_markup_value,
    NEW.labor_markup_value_type,
    NEW.labor_markup_value,
    NEW.equipment_markup_value_type,
    NEW.equipment_markup_value
  );

  IF markup_changed AND OLD.is_locked THEN
    RAISE EXCEPTION 'Locked estimate: markup cannot be changed'
      USING ERRCODE = '42501';
  END IF;

  view_settings_only := (
    to_jsonb(NEW) - 'detail_level' - 'show_markup' - 'updated_at'
  ) = (
    to_jsonb(OLD) - 'detail_level' - 'show_markup' - 'updated_at'
  );

  IF delete_changed THEN
    IF NOT jwt_has_project_permission(
      NEW.project_id,
      'delete_cost_estimation'
    ) THEN
      RAISE EXCEPTION 'Insufficient permissions: delete_cost_estimation required to mark as deleted'
      USING ERRCODE = '42501';
    END IF;
  END IF;

  IF lock_changed THEN
    IF NOT jwt_has_project_permission(
      NEW.project_id,
      'lock_cost_estimation'
    ) THEN
      RAISE EXCEPTION 'Insufficient permissions: lock_cost_estimation required to modify lock columns'
        USING ERRCODE = '42501';
    END IF;


    IF NEW.is_locked THEN
      NEW.locked_by_user_id := (auth.jwt()->'app_metadata'->>'internal_user_id')::uuid;
      NEW.locked_at := now();
    ELSE
      NEW.locked_by_user_id := NULL;
      NEW.locked_at := NULL;
    END IF;
  END IF;

  IF view_settings_only THEN
    NEW.updated_at := OLD.updated_at;
  ELSE
    NEW.updated_at = now();
  END IF;

  RETURN NEW;
END;
$$;
