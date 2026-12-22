-- Triggers for project_contacts

-- The server sets updated_at on every UPDATE, so it records when the last
-- upload arrived rather than what a phone's clock said.
CREATE OR REPLACE TRIGGER "set_project_contacts_updated_at"
  BEFORE UPDATE ON "public"."project_contacts"
  FOR EACH ROW EXECUTE FUNCTION "public"."set_current_timestamp_updated_at"();
