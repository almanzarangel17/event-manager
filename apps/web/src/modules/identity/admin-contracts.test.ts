import { describe, expect, it } from "vitest";

import {
  invitationSchema,
  roleRequiresMfa,
  sessionNeedsMfa,
} from "./admin-contracts";

describe("invitationSchema", () => {
  it("normalizes valid invitations", () => {
    expect(
      invitationSchema.parse({
        email: "  PERSON@EXAMPLE.COM ",
        role: "collaborator",
      }),
    ).toEqual({
      email: "person@example.com",
      role: "collaborator",
    });
  });

  it("rejects platform administrators and unknown roles", () => {
    expect(
      invitationSchema.safeParse({
        email: "person@example.com",
        role: "platform_admin",
      }).success,
    ).toBe(false);
  });
});

describe("MFA policy", () => {
  it.each(["org_admin", "manager", "approver"])(
    "requires aal2 for %s",
    (role) => {
      expect(roleRequiresMfa(role)).toBe(true);
      expect(sessionNeedsMfa(role, "aal1")).toBe(true);
      expect(sessionNeedsMfa(role, "aal2")).toBe(false);
    },
  );

  it.each(["collaborator", "auditor"])("does not block %s at aal1", (role) => {
    expect(roleRequiresMfa(role)).toBe(false);
    expect(sessionNeedsMfa(role, "aal1")).toBe(false);
  });
});
