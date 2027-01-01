-- CA-1613: keep the company name a user chose for their documents.
--
-- companies.name is filled in automatically at sign-up ("<first name>'s
-- company"), so it cannot go on a client document. letterhead_name holds only
-- a name the user typed. NULL means none was chosen, and the app shows its
-- "Add your company name" placeholder.
--
-- companies had RLS enabled with no policy. A member may now read their own
-- company and change letterhead_name, and no other column (CA-711 covers the
-- wider company policies).
--
-- Deploy order: this migration, then the PowerSync sync-config.yaml, then an
-- app build that writes letterhead_name (CA-1451).
--
-- Rollback (manual):
--   ALTER PUBLICATION powersync DROP TABLE public.companies;
--   DROP POLICY "companies_update_policy" ON public.companies;
--   DROP POLICY "companies_select_policy" ON public.companies;
--   GRANT UPDATE ON public.companies TO authenticated, anon;
--   ALTER TABLE public.companies DROP COLUMN letterhead_name;
--
-- https://ripplearc.youtrack.cloud/issue/CA-1613

ALTER TABLE "public"."companies"
    ADD COLUMN "letterhead_name" text,
    ADD CONSTRAINT "companies_letterhead_name_check"
        CHECK ("letterhead_name" = btrim("letterhead_name")
               AND char_length("letterhead_name") BETWEEN 1 AND 500);

CREATE POLICY "companies_select_policy" ON "public"."companies"
    FOR SELECT TO "authenticated"
    USING ("public"."jwt_user_is_company_member"("id"));

CREATE POLICY "companies_update_policy" ON "public"."companies"
    FOR UPDATE TO "authenticated"
    USING ("public"."jwt_user_is_company_member"("id"))
    WITH CHECK ("public"."jwt_user_is_company_member"("id"));

REVOKE UPDATE ON "public"."companies" FROM "authenticated", "anon";
GRANT UPDATE ("letterhead_name") ON "public"."companies" TO "authenticated";

ALTER PUBLICATION powersync ADD TABLE public.companies;
