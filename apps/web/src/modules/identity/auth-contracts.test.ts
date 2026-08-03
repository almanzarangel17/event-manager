import { describe, expect, it } from "vitest";

import {
  emailSchema,
  loginSchema,
  updatePasswordSchema,
} from "./auth-contracts";

describe("identity contracts", () => {
  it("normalizes email addresses", () => {
    expect(emailSchema.parse("USER@Example.COM")).toBe("user@example.com");
  });

  it("rejects empty credentials", () => {
    expect(
      loginSchema.safeParse({ email: "invalid", password: "" }).success,
    ).toBe(false);
  });

  it("accepts a matching strong password", () => {
    expect(
      updatePasswordSchema.safeParse({
        password: "Strong-Password-2026!",
        confirmation: "Strong-Password-2026!",
      }).success,
    ).toBe(true);
  });

  it("rejects password confirmation mismatch", () => {
    expect(
      updatePasswordSchema.safeParse({
        password: "Strong-Password-2026!",
        confirmation: "Different-Password-2026!",
      }).success,
    ).toBe(false);
  });
});
