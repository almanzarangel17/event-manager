import { describe, expect, it } from "vitest";

import {
  IMPORT_HEADERS,
  MAX_IMPORT_ROWS,
  parseCsv,
  validateImportMatrix,
} from "./campaign-import";

const validRow = [
  "ACME",
  "",
  "Lanzamiento, verano",
  "Awareness",
  "2026-08-01",
  "2026-08-31",
  "dop",
  "1500.50",
  "10000000-0000-4000-8000-000000000001",
  "META|GOOGLE",
];

describe("importador de campañas", () => {
  it("interpreta comas, comillas y saltos RFC 4180", () => {
    expect(parseCsv('a,b\r\n1,"dos, ""ok"""\r\n')).toEqual([
      ["a", "b"],
      ["1", 'dos, "ok"'],
    ]);
  });

  it("normaliza una fila válida y conserva su moneda", () => {
    const [result] = validateImportMatrix([[...IMPORT_HEADERS], validRow]);
    expect(result?.errors).toEqual([]);
    expect(result?.row?.currency).toBe("DOP");
    expect(result?.row?.name).toBe("Lanzamiento, verano");
  });

  it("reporta columnas ausentes y fechas inválidas", () => {
    expect(validateImportMatrix([["name"], ["Test"]])[0]?.errors[0]).toContain(
      "Faltan columnas",
    );
    const invalid = [...validRow];
    invalid[5] = "2026-07-01";
    expect(
      validateImportMatrix([[...IMPORT_HEADERS], invalid])[0]?.errors[0],
    ).toContain("end_date");
  });

  it("acota el lote al máximo documentado", () => {
    const rows = Array.from({ length: MAX_IMPORT_ROWS + 10 }, () => validRow);
    expect(validateImportMatrix([[...IMPORT_HEADERS], ...rows])).toHaveLength(
      MAX_IMPORT_ROWS,
    );
  });
});
