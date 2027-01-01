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

-- A new row must carry the id worked out from its project and email, and a row
-- keeps its id and project for good. Changing the email of a row is allowed and
-- keeps the id.
-- TODO: [CA-1177] after an email change, adding the old email again overwrites
-- this row, because both have the same id. Solve this when the app gets an
-- "Edit contact" screen.
-- https://ripplearc.youtrack.cloud/issue/CA-1177
CREATE OR REPLACE FUNCTION "public"."check_project_contact_identity"()
  RETURNS trigger
  LANGUAGE plpgsql
  SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.id IS DISTINCT FROM "public"."project_contact_id"(NEW.project_id, NEW.email) THEN
      RAISE EXCEPTION 'project contact id does not match its project and email'
        USING ERRCODE = 'check_violation';
    END IF;
  ELSIF NEW.id IS DISTINCT FROM OLD.id OR NEW.project_id IS DISTINCT FROM OLD.project_id THEN
    RAISE EXCEPTION 'the id and project of a project contact cannot change'
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END;
$$;

ALTER FUNCTION "public"."check_project_contact_identity"() OWNER TO "postgres";

CREATE OR REPLACE TRIGGER "check_project_contacts_identity"
  BEFORE INSERT OR UPDATE ON "public"."project_contacts"
  FOR EACH ROW EXECUTE FUNCTION "public"."check_project_contact_identity"();
