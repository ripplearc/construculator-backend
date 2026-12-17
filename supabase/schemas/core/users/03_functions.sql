-- Users Functions


-- Email Existence Check
-- Securely checks if an email exists without exposing email data

CREATE OR REPLACE FUNCTION "public"."check_email_exists"("email_input" "text") RETURNS boolean
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1
    FROM "users"
    WHERE email = email_input
  );
END;
$$;


ALTER FUNCTION "public"."check_email_exists"("email_input" "text") OWNER TO "postgres";


COMMENT ON FUNCTION "public"."check_email_exists"("email_input" "text") IS 'Securely checks if an email exists in the users table without exposing email data. Bypasses RLS for validation purposes only.';


-- Current Company
-- Returns the company id of the signed-in caller, or NULL if there is none.
-- Needed because company_users has RLS on and no policies.

CREATE OR REPLACE FUNCTION "public"."get_my_company_id"() RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  SELECT "company_users"."company_id"
  FROM "public"."company_users"
  JOIN "public"."users" ON "users"."id" = "company_users"."user_id"
  WHERE "users"."credential_id" = "auth"."uid"()
  ORDER BY "company_users"."date_associated", "company_users"."id"
  LIMIT 1
$$;


ALTER FUNCTION "public"."get_my_company_id"() OWNER TO "postgres";


REVOKE EXECUTE ON FUNCTION "public"."get_my_company_id"() FROM PUBLIC, "anon";
GRANT EXECUTE ON FUNCTION "public"."get_my_company_id"() TO "authenticated";


COMMENT ON FUNCTION "public"."get_my_company_id"() IS 'Returns the company id of the caller (found through auth.uid() and users.credential_id), or NULL if the caller has no company. Returns only the caller''s own company. Does not need the internal_user_id token claim.';


-- Ensure Company
-- Creates the caller's personal company if there is none, and returns its id.
-- Depends on create_personal_company() in 07_personal_company_trigger.sql.

CREATE OR REPLACE FUNCTION "public"."ensure_my_company"() RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
  v_user_id uuid;
  v_first_name text;
  v_company_id uuid;
BEGIN
  -- The row lock makes two calls for the same user wait for each other, so the
  -- second one finds the company the first one created.
  SELECT "id", "first_name" INTO v_user_id, v_first_name
  FROM "public"."users"
  WHERE "credential_id" = "auth"."uid"()
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT "company_id" INTO v_company_id
  FROM "public"."company_users"
  WHERE "user_id" = v_user_id
  ORDER BY "date_associated", "id"
  LIMIT 1;

  IF FOUND THEN
    RETURN v_company_id;
  END IF;

  RETURN "public"."create_personal_company"(v_user_id, v_first_name);
END;
$$;

ALTER FUNCTION "public"."ensure_my_company"() OWNER TO "postgres";

REVOKE EXECUTE ON FUNCTION "public"."ensure_my_company"() FROM PUBLIC, "anon";
GRANT EXECUTE ON FUNCTION "public"."ensure_my_company"() TO "authenticated";

COMMENT ON FUNCTION "public"."ensure_my_company"() IS 'Returns the caller''s company id, creating a personal company with an Admin company_users row first if the caller has none. Safe to call twice: the second call returns the same company. Returns NULL if the caller has no users row yet. The caller is found through auth.uid() and users.credential_id.';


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
