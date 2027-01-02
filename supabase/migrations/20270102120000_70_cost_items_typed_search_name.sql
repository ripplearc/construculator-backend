-- CA-1620: Add cost_items.typed_search_name, the name the user typed before
-- the app appended a sample product to the item name.
--
-- Picking a sample rate turns the typed "interior paint" into the item name
-- "interior paint · ProClassic". The Sample rate note on the estimate's card
-- has to name what the user typed, and the saved line did not keep it.
--
-- The column is nullable and additive, like the other type-specific columns
-- on this shared table. NULL means that no product was appended to a typed
-- name, that the user changed the name afterwards, or that the line was saved
-- before this column existed. The app then uses item_name. Equipment and
-- Labor rows leave it NULL.
--
-- It is text with no length limit and no CHECK. Nothing on the server uses
-- this value, so it must not be a reason to refuse a line.
--
-- The edit log leaves it out. The Logs screen lists every key of
-- editedFields, and the typed name is not a field on any screen. So
-- log_cost_item_edited() drops the key, and the WHEN clause of
-- trigger_log_cost_item_edited does not list the column.
--
-- Merge order: this migration first, then the app PR. An app that knows the
-- column sends it with each line it adds or changes, also when it is NULL,
-- and a server without the column refuses that write.
--
-- PowerSync needs no change: no sync stream reads cost_items.
--
-- Written by hand because config.toml declares schema_paths = [], so the CLI
-- has nothing to diff against. The files in
-- supabase/schemas/cost_management/cost_items/ are updated alongside.
--
-- Rollback (manual; Supabase migrations are append-only): recreate
-- log_cost_item_edited() without "- 'typed_search_name'", then
--   ALTER TABLE public.cost_items DROP COLUMN typed_search_name;
--
-- https://ripplearc.youtrack.cloud/issue/CA-1620

ALTER TABLE ONLY "public"."cost_items"
    ADD COLUMN "typed_search_name" text;

CREATE OR REPLACE FUNCTION "public"."log_cost_item_edited"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_user_id uuid;
  v_edited_fields jsonb;
  v_old_json jsonb;
  v_new_json jsonb;
BEGIN
  -- Get internal_user_id from JWT app_metadata (migrated from database lookup)
  BEGIN
    v_user_id := (auth.jwt()->'app_metadata'->>'internal_user_id')::uuid;
  EXCEPTION WHEN OTHERS THEN
    v_user_id := NULL;
  END;

  -- Skip logging if no authenticated user (service role or migration context)
  IF v_user_id IS NULL THEN
    RAISE NOTICE 'log_cost_item_edited: skipped logging for item %, no authenticated user (service role or migration context)', NEW.id;
    RETURN NEW;
  END IF;

  -- Convert rows to jsonb once, excluding metadata fields and
  -- typed_search_name, which no screen shows as a field
  v_old_json := to_jsonb(OLD) - 'id' - 'estimate_id' - 'created_at' - 'updated_at' - 'deleted_at' - 'typed_search_name';
  v_new_json := to_jsonb(NEW) - 'id' - 'estimate_id' - 'created_at' - 'updated_at' - 'deleted_at' - 'typed_search_name';

  -- Single-pass aggregation: no loop, no concatenations
  SELECT jsonb_object_agg(key, jsonb_build_object('oldValue', v_old_json->key, 'newValue', v_new_json->key))
  INTO v_edited_fields
  FROM jsonb_each(v_old_json)
  WHERE v_old_json->key IS DISTINCT FROM v_new_json->key;

  -- Only log if there are changes
  IF v_edited_fields IS NOT NULL THEN
    PERFORM log_cost_estimate_activity(
      NEW.estimate_id, 'cost_item_edited', 'Cost item edited: ' || NEW.item_name,
      v_user_id, jsonb_build_object('costItemId', NEW.id::text, 'costItemName', NEW.item_name, 'costItemType', NEW.item_type::text, 'editedFields', v_edited_fields)
    );
  END IF;

  RETURN NEW;
END;
$$;
