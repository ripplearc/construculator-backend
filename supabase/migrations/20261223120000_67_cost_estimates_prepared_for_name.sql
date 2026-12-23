-- CA-1613: keep the name printed under Prepared for on the estimate.
--
-- The estimate holds the name itself, not a reference to a project contact, so
-- the name stays on the document if the contact is later removed. NULL means no
-- name: the app shows its "Add a name" placeholder.
--
-- The checks match project_contacts_name_check: the app cuts a name at 60
-- visible characters, and one visible character can be several code points.
--
-- The update guard needs no change: the new column is not immutable, needs
-- edit_cost_estimation through the update policy, and moves updated_at like any
-- other edit.
--
-- Written by hand: config.toml declares schema_paths = []. The schemas/ files
-- are updated alongside.
--
-- Deploy order: this migration, then the PowerSync sync-config.yaml, then an app
-- build that writes prepared_for_name (CA-1451).
--
-- Rollback (manual):
--   ALTER TABLE public.cost_estimates DROP COLUMN prepared_for_name;
--
-- https://ripplearc.youtrack.cloud/issue/CA-1613

ALTER TABLE "public"."cost_estimates"
    ADD COLUMN "prepared_for_name" text,
    ADD CONSTRAINT "cost_estimates_prepared_for_name_check"
        CHECK ("prepared_for_name" = btrim("prepared_for_name")
               AND char_length("prepared_for_name") BETWEEN 1 AND 500);
