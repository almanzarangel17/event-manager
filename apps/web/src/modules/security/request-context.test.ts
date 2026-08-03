import { describe, expect, it } from "vitest";

import { redactLogContext, requestId, subjectHash } from "./request-context";

describe("contexto seguro de petición", () => {
  it("conserva un UUID válido y reemplaza otro valor", () => {
    const valid = "123e4567-e89b-42d3-a456-426614174000";
    expect(requestId(valid)).toBe(valid);
    expect(requestId("not-an-id")).toMatch(
      /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab]/,
    );
  });

  it("redacta claves sensibles sin perder contexto seguro", () => {
    expect(
      redactLogContext({
        code: "42501",
        password: "never-log-me",
        refreshToken: "never-log-me",
      }),
    ).toEqual({
      code: "42501",
      password: "[REDACTED]",
      refreshToken: "[REDACTED]",
    });
  });

  it("genera identificadores irreversibles estables con pepper", () => {
    expect(subjectHash("127.0.0.1", "pepper")).toBe(
      subjectHash("127.0.0.1", "pepper"),
    );
    expect(subjectHash("127.0.0.1", "pepper")).not.toContain("127.0.0.1");
  });
});
