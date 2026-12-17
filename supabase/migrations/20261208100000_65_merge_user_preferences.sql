-- CA-1224: add merge_user_preferences(), which sets one key of the caller's
-- users.user_preferences on the server so a client with an out-of-date copy of
-- the profile cannot write other keys back. The app calls it to save the
-- calculator settings.
--
-- Written by hand because config.toml declares schema_paths = [], so the CLI
-- has nothing to diff against.
-- Mirrors the merge_user_preferences() function in
-- supabase/schemas/core/users/03_functions.sql.
-- https://ripplearc.youtrack.cloud/issue/CA-1224


-- Merge User Preference
-- Sets one top-level key of the caller's users.user_preferences and leaves
-- every other key as the server holds it. Runs as the caller (SECURITY
-- INVOKER), so the users_owner_full_access policy limits it to the caller's
-- own row. Returns the updated row, or no row when the caller has no profile.

CREATE OR REPLACE FUNCTION "public"."merge_user_preferences"("p_key" "text", "p_value" "jsonb")
    RETURNS SETOF "public"."users"
    LANGUAGE "plpgsql"
    SECURITY INVOKER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  IF "p_key" IS NULL OR "btrim"("p_key") = '' THEN
    RAISE EXCEPTION 'merge_user_preferences: key must not be empty'
      USING ERRCODE = '22023';
  END IF;

  IF "btrim"("p_key") <> "p_key" THEN
    RAISE EXCEPTION 'merge_user_preferences: key must not start or end with a space'
      USING ERRCODE = '22023';
  END IF;

  IF "p_value" IS NULL OR "jsonb_typeof"("p_value") = 'null' THEN
    RAISE EXCEPTION 'merge_user_preferences: value must not be NULL'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM "public"."users"
    WHERE "credential_id" = "auth"."uid"()
      AND "jsonb_typeof"("user_preferences") <> 'object'
  ) THEN
    RAISE EXCEPTION 'merge_user_preferences: stored preferences must be an object'
      USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  UPDATE "public"."users"
  SET "user_preferences" = "user_preferences" || "jsonb_build_object"("p_key", "p_value")
  WHERE "credential_id" = "auth"."uid"()
  RETURNING *;
END;
$$;


ALTER FUNCTION "public"."merge_user_preferences"("p_key" "text", "p_value" "jsonb") OWNER TO "postgres";


REVOKE EXECUTE ON FUNCTION "public"."merge_user_preferences"("p_key" "text", "p_value" "jsonb") FROM PUBLIC, "anon";
GRANT EXECUTE ON FUNCTION "public"."merge_user_preferences"("p_key" "text", "p_value" "jsonb") TO "authenticated";


COMMENT ON FUNCTION "public"."merge_user_preferences"("p_key" "text", "p_value" "jsonb") IS 'Sets one top-level key of the caller''s users.user_preferences and keeps every other key as stored, so a client holding an out-of-date copy of the profile cannot write old values back. Runs as the caller; users_owner_full_access limits it to the caller''s own row. Returns the updated row, or no row if the caller has no profile. Refuses an empty or blank key, a key with spaces at the start or end, an SQL NULL or JSON null value, and a stored value that is not an object, with error 22023.';
