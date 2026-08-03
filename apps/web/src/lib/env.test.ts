import { describe, expect, it } from "vitest";

import { parsePublicEnv } from "./env";
import { parseServerEnv } from "./env-server";

const publicInput = {
  NEXT_PUBLIC_SUPABASE_URL: "http://127.0.0.1:54321",
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: "local-publishable-key-for-tests",
};

describe("environment validation", () => {
  it("accepts the documented public variables", () => {
    expect(parsePublicEnv(publicInput)).toEqual(publicInput);
  });

  it("rejects a malformed Supabase URL", () => {
    expect(() =>
      parsePublicEnv({
        ...publicInput,
        NEXT_PUBLIC_SUPABASE_URL: "not-a-url",
      }),
    ).toThrow();
  });

  it("requires server-only variables in server context", () => {
    expect(() => parseServerEnv(publicInput)).toThrow();
  });

  it("treats empty optional server variables as not configured", () => {
    expect(
      parseServerEnv({
        ...publicInput,
        APP_URL: "http://localhost:3000",
        RATE_LIMIT_STORE_TOKEN: "",
        RATE_LIMIT_STORE_URL: "",
        SUPABASE_SERVICE_ROLE_KEY: "local-service-role-key-for-tests",
      }),
    ).toEqual({
      ...publicInput,
      APP_URL: "http://localhost:3000",
      SUPABASE_SERVICE_ROLE_KEY: "local-service-role-key-for-tests",
    });
  });
});
