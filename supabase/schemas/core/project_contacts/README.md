# Project Contacts Module

## Overview

`project_contacts` holds the people an estimate of a project can be prepared
for or sent to (CA-1645). A contact belongs to the project and shows on every
estimate of it.

## Table Structure

- `id`: UUID primary key, given by the client (worked out from the project and
  the email)
- `project_id`: FK to `projects.id`, `ON DELETE CASCADE`
- `name`, `email`: required, with no spaces at their ends
- `role`: optional, a code: `homeowner`, `general_contractor`,
  `property_manager`, `architect`, `subcontractor`, `supplier` or `other`.
  Only its length is checked, so a newer app can add a code.
- `other_role`: optional, the person's own words when `role` is `other`
- `created_at`, `updated_at`

## Rules

- One email on one project is one contact, compared with A to Z lower-cased
  (`project_contacts_project_email_key`).
- Read with `get_cost_estimations`, add and change with
  `edit_cost_estimation`. No delete policy.
- Synced to the phone by the `user_cost_estimates` stream.

`created_at` keeps the value of the first upload. A later add of the same contact from another phone does not change it.

The `id` is `project_contact_id(project_id, email)`, the same formula as `ProjectContactId` in the app. An insert with another id is refused, and a row keeps its id and project.

The id is checked against the project and email only when a row is added. If the email changes later, the row keeps its old id.
