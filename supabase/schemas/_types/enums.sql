CREATE TYPE "public"."attachment_parent_type_enum" AS ENUM (
    'CostEstimate',
    'Calculation'
);


ALTER TYPE "public"."attachment_parent_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."attachment_type_enum" AS ENUM (
    'Photo',
    'Document'
);


ALTER TYPE "public"."attachment_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."calculation_type_enum" AS ENUM (
    'area',
    'volume',
    'slope'
);


ALTER TYPE "public"."calculation_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."comment_status_enum" AS ENUM (
    'visible',
    'deleted'
);


ALTER TYPE "public"."comment_status_enum" OWNER TO "postgres";


CREATE TYPE "public"."context_type_enum" AS ENUM (
    'project',
    'user_account'
);


ALTER TYPE "public"."context_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."cost_item_type_enum" AS ENUM (
    'material',
    'labor',
    'equipment'
);


ALTER TYPE "public"."cost_item_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."document_category_enum" AS ENUM (
    'Drawing',
    'RFI',
    'Receipts',
    'Other'
);


ALTER TYPE "public"."document_category_enum" OWNER TO "postgres";


CREATE TYPE "public"."general_status_enum" AS ENUM (
    'active',
    'inactive'
);


ALTER TYPE "public"."general_status_enum" OWNER TO "postgres";

CREATE TYPE "public"."labor_calc_method_enum" AS ENUM (
    'per_day',
    'per_hour',
    'per_unit'
);


ALTER TYPE "public"."labor_calc_method_enum" OWNER TO "postgres";


-- equipment_pricing_method_enum ('day'/'job') is defined alongside
-- CA-1145's your_rates table (PR #57), which needs it first for
-- your_rates.equipment_method — reused here by cost_items.pricing_method
-- rather than redeclared, since it's the same EquipmentPricingMethod
-- Dart enum both tables store.


CREATE TYPE "public"."rate_status_enum" AS ENUM (
    'sample_rate_unverified',
    'own_rate_unconfirmed',
    'own_rate_confirmed',
    'missing'
);


ALTER TYPE "public"."rate_status_enum" OWNER TO "postgres";


CREATE TYPE "public"."quantity_provenance_enum" AS ENUM (
    'manual',
    'from_calculator'
);


ALTER TYPE "public"."quantity_provenance_enum" OWNER TO "postgres";


CREATE TYPE "public"."markup_type_enum" AS ENUM (
    'overall',
    'granular'
);


ALTER TYPE "public"."markup_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."markup_value_type_enum" AS ENUM (
    'percentage',
    'amount'
);


ALTER TYPE "public"."markup_value_type_enum" OWNER TO "postgres";


CREATE TYPE "public"."estimate_detail_level_enum" AS ENUM (
    'detailed',
    'summary',
    'quantities'
);


ALTER TYPE "public"."estimate_detail_level_enum" OWNER TO "postgres";


CREATE TYPE "public"."membership_status_enum" AS ENUM (
    'invited',
    'joined',
    'declined'
);


ALTER TYPE "public"."membership_status_enum" OWNER TO "postgres";


CREATE TYPE "public"."notification_read_status_enum" AS ENUM (
    'unread',
    'read'
);


ALTER TYPE "public"."notification_read_status_enum" OWNER TO "postgres";

CREATE TYPE "public"."notification_type_enum" AS ENUM (
    'project_invite',
    'comment_mention',
    'task_assigned',
    'estimate_locked',
    'file_validated',
    'invite_accepted',
    'invite_declined'
);


ALTER TYPE "public"."notification_type_enum" OWNER TO "postgres";

CREATE TYPE "public"."project_status_enum" AS ENUM (
    'active',
    'archived'
);


ALTER TYPE "public"."project_status_enum" OWNER TO "postgres";


CREATE TYPE "public"."storage_provider_enum" AS ENUM (
    'google_drive',
    'one_drive',
    'dropbox'
);


ALTER TYPE "public"."storage_provider_enum" OWNER TO "postgres";


CREATE TYPE "public"."thread_resolution_status_enum" AS ENUM (
    'unresolved',
    'resolved'
);


ALTER TYPE "public"."thread_resolution_status_enum" OWNER TO "postgres";


CREATE TYPE "public"."user_profile_status_enum" AS ENUM (
    'active',
    'inactive'
);


ALTER TYPE "public"."user_profile_status_enum" OWNER TO "postgres";


CREATE TYPE "public"."cost_estimation_activity_type_enum" AS ENUM (
    'cost_estimation_created',
    'cost_estimation_renamed',
    'cost_estimation_exported',
    'cost_estimation_locked',
    'cost_estimation_unlocked',
    'cost_estimation_deleted',
    'cost_item_added',
    'cost_item_edited',
    'cost_item_removed',
    'cost_item_duplicated',
    'task_assigned',
    'task_unassigned',
    'cost_file_uploaded',
    'cost_file_deleted',
    'attachment_added',
    'attachment_removed',
    'cost_estimation_sent',
    'cost_estimation_send_failed',
    'cost_estimation_opened',
    'cost_estimation_revoked',
    'cost_estimation_approved',
    'cost_estimation_changes_requested',
    'cost_estimation_pdf_shared',
    'cost_file_updated'
);

ALTER TYPE "public"."cost_estimation_activity_type_enum" OWNER TO "postgres";


-- Consent documents, versioned independently of one another. Values are the
-- wire contract with the Flutter client (consent_wire_values.dart).

CREATE TYPE "public"."consent_type_enum" AS ENUM (
    'terms_and_privacy',
    'analytics'
);


ALTER TYPE "public"."consent_type_enum" OWNER TO "postgres";


-- What a single user_consents row states. Withdrawing appends a 'withdrawn'
-- row rather than deleting the acceptance, so the log separates consent that
-- was revoked from consent never given.

CREATE TYPE "public"."consent_action_enum" AS ENUM (
    'accepted',
    'withdrawn'
);


ALTER TYPE "public"."consent_action_enum" OWNER TO "postgres";


-- Equipment pricing strategy for a your_rates row. Values are the wire
-- contract with the Flutter EquipmentPricingMethod enum's .name output
-- (cost_item_entity.dart) -- not a design choice made here.

CREATE TYPE "public"."equipment_pricing_method_enum" AS ENUM (
    'day',
    'job'
);


ALTER TYPE "public"."equipment_pricing_method_enum" OWNER TO "postgres";


-- The seven calculator trade stores (UX Design Doc term 2.16): which store a
-- user_calculator_stores row belongs to. The app's row mapper reads the
-- row's "values" object by this kind. Rates are not a store here: since
-- CA-1304 the calculator's rates are the company's your_rates rows, and
-- CA-1398 (migration 58) dropped the 'rate' kind. waste stays, a percent the
-- calculator applies to a cost rather than a price.

CREATE TYPE "public"."calculator_store_kind_enum" AS ENUM (
    'sheet_size',
    'masonry_piece',
    'footing_section',
    'on_centre_spacing',
    'fence_config',
    'waste',
    'density'
);


ALTER TYPE "public"."calculator_store_kind_enum" OWNER TO "postgres";
