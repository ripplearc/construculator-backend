-- RLS policies for project_contacts
--
-- The same permissions as the project's estimate data (cost_items): reading
-- needs get_cost_estimations, adding and changing need edit_cost_estimation.
-- The sync stream in powersync/sync-config.yaml mirrors the read rule.
--
-- There is no delete policy: a removed contact is to be hidden, not erased.
-- A project's own deletion still removes its contacts.

ALTER TABLE "public"."project_contacts" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "project_contacts_select_policy" ON "public"."project_contacts"
  FOR SELECT TO "authenticated"
  USING ("public"."jwt_has_project_permission"("project_id", 'get_cost_estimations'));

CREATE POLICY "project_contacts_insert_policy" ON "public"."project_contacts"
  FOR INSERT TO "authenticated"
  WITH CHECK ("public"."jwt_has_project_permission"("project_id", 'edit_cost_estimation'));

CREATE POLICY "project_contacts_update_policy" ON "public"."project_contacts"
  FOR UPDATE TO "authenticated"
  USING ("public"."jwt_has_project_permission"("project_id", 'edit_cost_estimation'))
  WITH CHECK ("public"."jwt_has_project_permission"("project_id", 'edit_cost_estimation'));
