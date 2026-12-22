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
-- https://ripplearc.youtrack.cloud/issue/CA-1645

-- project_contacts table
-- The people an estimate of a project can be prepared for or sent to. A
-- contact belongs to the project, not to one estimate (CUJ 7, Sub-flow F).
--
-- The app cuts name at 60 visible characters and role at 40. One visible
-- character can be several code points, so the checks here are looser and only
-- stop a value no screen can produce.
--
-- The app gives a contact the id worked out from its project and email, so two
-- phones that add one person offline end with one row.

CREATE TABLE IF NOT EXISTS "public"."project_contacts" (
  "id"         uuid PRIMARY KEY,
  "project_id" uuid NOT NULL REFERENCES "public"."projects"("id") ON DELETE CASCADE,
  "name"       text NOT NULL,
  "role"       text,
  "email"      text NOT NULL,
  "created_at" timestamptz NOT NULL DEFAULT (now()),
  "updated_at" timestamptz NOT NULL DEFAULT (now()),

  CONSTRAINT "project_contacts_name_check"
    CHECK ("name" = btrim("name") AND char_length("name") BETWEEN 1 AND 500),
  CONSTRAINT "project_contacts_role_check"
    CHECK ("role" IS NULL OR char_length("role") <= 500),
  CONSTRAINT "project_contacts_email_check"
    CHECK ("email" = btrim("email") AND char_length("email") BETWEEN 1 AND 254)
);

ALTER TABLE "public"."project_contacts" OWNER TO "postgres";

-- Indexes for project_contacts

-- One email on one project is one person, compared with case ignored. The
-- index also serves the lookup of a project's contacts.
CREATE UNIQUE INDEX IF NOT EXISTS "project_contacts_project_email_key"
  ON "public"."project_contacts" ("project_id", lower("email"));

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

ALTER PUBLICATION powersync ADD TABLE public.project_contacts;
