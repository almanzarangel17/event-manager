"use server";

import { redirect } from "next/navigation";
import { headers } from "next/headers";

import { createClient } from "@/infrastructure/supabase/server";
import { parseServerEnv } from "@/lib/env-server";
import {
  emailSchema,
  loginSchema,
  updatePasswordSchema,
} from "@/modules/identity/auth-contracts";
import { recordOperationalEvent } from "@/modules/security/rate-limit";
import { requestId } from "@/modules/security/request-context";

export async function login(formData: FormData) {
  const parsed = loginSchema.safeParse({
    email: formData.get("email"),
    password: formData.get("password"),
  });

  if (!parsed.success) {
    redirect("/login?error=invalid_input");
  }

  const supabase = await createClient();
  const headerStore = await headers();
  const currentRequestId = requestId(headerStore.get("x-request-id"));
  const { error } = await supabase.auth.signInWithPassword(parsed.data);

  if (error) {
    await recordOperationalEvent({
      category: "authentication",
      context: { reason: "invalid_credentials" },
      eventName: "auth.login",
      requestId: currentRequestId,
      result: "failure",
    });
    redirect("/login?error=invalid_credentials");
  }

  await recordOperationalEvent({
    actorUserId: (await supabase.auth.getClaims()).data?.claims?.sub ?? null,
    category: "authentication",
    eventName: "auth.login",
    requestId: currentRequestId,
    result: "success",
  });
  redirect("/dashboard");
}

export async function logout() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/login");
}

export async function requestPasswordReset(formData: FormData) {
  const parsed = emailSchema.safeParse(formData.get("email"));

  if (parsed.success) {
    const env = parseServerEnv({
      NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL,
      NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
        process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
      SUPABASE_SERVICE_ROLE_KEY: process.env.SUPABASE_SERVICE_ROLE_KEY,
      APP_URL: process.env.APP_URL,
      RATE_LIMIT_STORE_URL: process.env.RATE_LIMIT_STORE_URL,
      RATE_LIMIT_STORE_TOKEN: process.env.RATE_LIMIT_STORE_TOKEN,
    });
    const supabase = await createClient();

    await supabase.auth.resetPasswordForEmail(parsed.data, {
      redirectTo: `${env.APP_URL}/auth/callback?next=/update-password`,
    });
  }

  redirect("/forgot-password?sent=1");
}

export async function updatePassword(formData: FormData) {
  const parsed = updatePasswordSchema.safeParse({
    password: formData.get("password"),
    confirmation: formData.get("confirmation"),
  });

  if (!parsed.success) {
    redirect("/update-password?error=invalid_password");
  }

  const supabase = await createClient();
  const { error } = await supabase.auth.updateUser({
    password: parsed.data.password,
  });

  if (error) {
    redirect("/update-password?error=update_failed");
  }

  redirect("/dashboard");
}
