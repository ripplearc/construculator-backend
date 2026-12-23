-- CA-1647: keep each estimate's own copy of the company name.
--
-- The account keeps the name for new estimates (companies.letterhead_name).
-- Each draft estimate holds its own copy, so a copy that was sent does not
-- change when the account name does. NULL means no name: the app shows its
-- "Add your company name" placeholder.
--
-- The checks match companies_letterhead_name_check.
--
-- The update guard needs no change: the new column is not immutable, needs
-- edit_cost_estimation through the update policy, and moves updated_at like any
-- other edit.
--
-- Written by hand: config.toml declares schema_paths = []. The schemas/ files
-- are updated alongside.
--
-- Deploy order: this migration, then the PowerSync sync-config.yaml, then an app
-- build that writes company_name (CA-1451).
--
-- Rollback (manual):
--   ALTER TABLE public.cost_estimates DROP COLUMN company_name;
--
-- https://ripplearc.youtrack.cloud/issue/CA-1647

ALTER TABLE "public"."cost_estimates"
    ADD COLUMN "company_name" text,
    ADD CONSTRAINT "cost_estimates_company_name_check"
        CHECK ("company_name" = btrim("company_name")
               AND char_length("company_name") BETWEEN 1 AND 500);
