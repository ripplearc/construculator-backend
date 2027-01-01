-- CA-1645: project_contacts, the people an estimate of a project can be
-- prepared for or sent to (CUJ 7 and CUJ 8), with its RLS policies and its
-- place in the PowerSync publication.
--
-- Written by hand because config.toml declares schema_paths = [], so the CLI
-- has nothing to diff against. Mirrors
-- supabase/schemas/core/project_contacts/; keep them in step.
--
-- Rollback (manual; Supabase migrations are append-only):
--   ALTER PUBLICATION powersync DROP TABLE public.project_contacts;
--   DROP TABLE public.project_contacts;
--   DROP FUNCTION public.check_project_contact_identity();
--   DROP FUNCTION public.keep_project_contact_created_at();
--   DROP FUNCTION public.project_contact_id(uuid, text);
--   DROP FUNCTION public.project_contact_email_key(text);
-- https://ripplearc.youtrack.cloud/issue/CA-1645

-- project_contacts table
-- The people an estimate of a project can be prepared for or sent to. A
-- contact belongs to the project, not to one estimate (CUJ 7, Sub-flow F).
--
-- role holds a code from the app's list of roles, and other_role the person's
-- own words when the code is 'other'. The list is not checked here, so a role
-- added by a newer app is accepted.
--
-- The app cuts name at 60 visible characters and other_role at 40. One visible
-- character can be several code points, so the checks here are looser and only
-- stop a value no screen can produce.
--
-- The id of a contact is worked out from its project and email, so two phones
-- that add one person offline end with one row. An insert with another id is
-- refused (04_triggers.sql), so nobody can take the id of another project's
-- contact. Only the letters A to Z are lower-cased, because the app (Dart) and
-- Postgres lower-case some other letters differently.
--
-- The namespace and the text joined here must match ProjectContactId in the
-- app. Its examples are checked by project_contacts_test.sql and by
-- project_contact_id_test.dart.

CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";

CREATE OR REPLACE FUNCTION "public"."project_contact_email_key"("email" "text")
  RETURNS "text"
  LANGUAGE "sql" IMMUTABLE PARALLEL SAFE
  SET "search_path" TO ''
AS $$
  SELECT translate(btrim("email"),
    'ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz')
$$;

CREATE OR REPLACE FUNCTION "public"."project_contact_id"("project_id" "uuid", "email" "text")
  RETURNS "uuid"
  LANGUAGE "sql" IMMUTABLE PARALLEL SAFE
  SET "search_path" TO ''
AS $$
  SELECT extensions.uuid_generate_v5(
    '3f6c1f0e-6a0b-4f43-9d0e-9f2a5f4b7c11'::"uuid",
    "project_id"::"text" || '|' || "public"."project_contact_email_key"("email")
  )
$$;

ALTER FUNCTION "public"."project_contact_email_key"("text") OWNER TO "postgres";
ALTER FUNCTION "public"."project_contact_id"("uuid", "text") OWNER TO "postgres";
REVOKE EXECUTE ON FUNCTION "public"."project_contact_id"("uuid", "text") FROM PUBLIC, "anon";

CREATE TABLE IF NOT EXISTS "public"."project_contacts" (
  "id"         uuid PRIMARY KEY,
  "project_id" uuid NOT NULL REFERENCES "public"."projects"("id") ON DELETE CASCADE,
  "name"       text NOT NULL,
  "role"       text,
  "other_role" text,
  "email"      text NOT NULL,
  "created_at" timestamptz NOT NULL DEFAULT (now()),
  "updated_at" timestamptz NOT NULL DEFAULT (now()),

  CONSTRAINT "project_contacts_name_check"
    CHECK ("name" = btrim("name") AND char_length("name") BETWEEN 1 AND 500),
  CONSTRAINT "project_contacts_role_check"
    CHECK ("role" IS NULL OR char_length("role") <= 500),
  CONSTRAINT "project_contacts_other_role_check"
    CHECK ("other_role" IS NULL OR char_length("other_role") <= 500),
  CONSTRAINT "project_contacts_email_check"
    CHECK ("email" = btrim("email") AND char_length("email") BETWEEN 1 AND 254)
);

ALTER TABLE "public"."project_contacts" OWNER TO "postgres";

-- Indexes for project_contacts

-- One email on one project is one person, compared with A to Z lower-cased.
-- The index also serves the lookup of a project's contacts.
CREATE UNIQUE INDEX IF NOT EXISTS "project_contacts_project_email_key"
  ON "public"."project_contacts" ("project_id", "public"."project_contact_email_key"("email"));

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

ALTER PUBLICATION powersync ADD TABLE public.project_contacts;
