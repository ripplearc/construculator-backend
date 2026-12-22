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
