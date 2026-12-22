-- Triggers for project_contacts

-- The server sets updated_at on every UPDATE, so it records when the last
-- upload arrived rather than what a phone's clock said.
CREATE OR REPLACE TRIGGER "set_project_contacts_updated_at"
  BEFORE UPDATE ON "public"."project_contacts"
  FOR EACH ROW EXECUTE FUNCTION "public"."set_current_timestamp_updated_at"();

-- A second phone's add of the same person arrives as an upsert that carries
-- its own created_at, so the first one is kept.
CREATE OR REPLACE FUNCTION "public"."keep_project_contact_created_at"()
  RETURNS trigger
  LANGUAGE plpgsql
  SET search_path = ''
AS $$
BEGIN
  NEW.created_at := OLD.created_at;
  RETURN NEW;
END;
$$;

ALTER FUNCTION "public"."keep_project_contact_created_at"() OWNER TO "postgres";

CREATE OR REPLACE TRIGGER "keep_project_contacts_created_at"
  BEFORE UPDATE ON "public"."project_contacts"
  FOR EACH ROW EXECUTE FUNCTION "public"."keep_project_contact_created_at"();
