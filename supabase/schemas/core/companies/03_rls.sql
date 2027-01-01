-- Companies RLS Policies

-- TODO: [CA-711] Add the wider policies for companies once company-level
-- permission helpers are confirmed.
-- https://ripplearc.youtrack.cloud/issue/CA-711
-- Until then a member may read their own company and change only its
-- letterhead_name (CA-1613); everything else stays denied.

ALTER TABLE "public"."companies" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "companies_select_policy" ON "public"."companies"
    FOR SELECT TO "authenticated"
    USING ("public"."jwt_user_is_company_member"("id"));

CREATE POLICY "companies_update_policy" ON "public"."companies"
    FOR UPDATE TO "authenticated"
    USING ("public"."jwt_user_is_company_member"("id"))
    WITH CHECK ("public"."jwt_user_is_company_member"("id"));

REVOKE UPDATE ON "public"."companies" FROM "authenticated", "anon";
GRANT UPDATE ("letterhead_name") ON "public"."companies" TO "authenticated";
