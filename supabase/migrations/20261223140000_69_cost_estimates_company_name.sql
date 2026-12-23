-- CA-1647: keep each estimate's own copy of the company name.
--
-- The account keeps the name for new estimates (companies.letterhead_name).
-- Each draft estimate holds its own copy, so a copy that was sent does not
-- change when the account name does. NULL means no name: the app shows its
-- "Add your company name" placeholder.
--
-- The checks match companies_letterhead_name_check.
--
-- The new column is not immutable and needs edit_cost_estimation through the
-- update policy. The update guard (check_cost_estimate_update_permissions, last
-- written by 20261202100000) changes in one way: an update of company_name, like
-- one of detail_level or show_markup, leaves updated_at as it was. One save
-- writes the name to every draft, and the drafts are listed most recently
-- changed first, so moving the time would reorder the list by upload order. A
-- change to any other column still sets updated_at.
--
-- Written by hand: config.toml declares schema_paths = []. The schemas/ files
-- are updated alongside.
--
-- Deploy order: this migration, then the PowerSync sync-config.yaml, then an app
-- build that writes company_name (CA-1451).
--
-- Rollback (manual): recreate the guard from 20261202100000, then
--   ALTER TABLE public.cost_estimates DROP COLUMN company_name;
--
-- https://ripplearc.youtrack.cloud/issue/CA-1647

ALTER TABLE "public"."cost_estimates"
    ADD COLUMN "company_name" text,
    ADD CONSTRAINT "cost_estimates_company_name_check"
        CHECK ("company_name" = btrim("company_name")
               AND char_length("company_name") BETWEEN 1 AND 500);

CREATE OR REPLACE FUNCTION "public"."check_cost_estimate_update_permissions"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
DECLARE
  delete_changed boolean;
  lock_changed boolean;
  immutable_changed boolean;
  markup_changed boolean;
  keeps_edit_time boolean;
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

  keeps_edit_time := (
    to_jsonb(NEW) - 'detail_level' - 'show_markup' - 'company_name' - 'updated_at'
  ) = (
    to_jsonb(OLD) - 'detail_level' - 'show_markup' - 'company_name' - 'updated_at'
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

  IF keeps_edit_time THEN
    NEW.updated_at := OLD.updated_at;
  ELSE
    NEW.updated_at = now();
  END IF;

  RETURN NEW;
END;
$$;
