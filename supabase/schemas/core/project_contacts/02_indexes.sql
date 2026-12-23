-- Indexes for project_contacts

-- One email on one project is one person, compared with A to Z lower-cased.
-- The index also serves the lookup of a project's contacts.
CREATE UNIQUE INDEX IF NOT EXISTS "project_contacts_project_email_key"
  ON "public"."project_contacts" ("project_id", "public"."project_contact_email_key"("email"));
