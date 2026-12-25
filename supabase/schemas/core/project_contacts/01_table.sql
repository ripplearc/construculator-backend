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
