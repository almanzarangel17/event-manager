import "server-only";

import { createClient } from "@supabase/supabase-js";

import { parseServerEnv } from "@/lib/env-server";

export function createAdminClient() {
  const env = parseServerEnv({
    NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
      process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
    SUPABASE_SERVICE_ROLE_KEY: process.env.SUPABASE_SERVICE_ROLE_KEY,
    APP_URL: process.env.APP_URL,
    RATE_LIMIT_STORE_URL: process.env.RATE_LIMIT_STORE_URL,
    RATE_LIMIT_STORE_TOKEN: process.env.RATE_LIMIT_STORE_TOKEN,
  });

  return createClient(
    env.NEXT_PUBLIC_SUPABASE_URL,
    env.SUPABASE_SERVICE_ROLE_KEY,
    {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    },
  );
}
