import { describe, expect, it } from "vitest";

import { createCsv, escapeCsvCell, neutralizeSpreadsheetFormula } from "./csv";

describe("CSV seguro", () => {
  it.each(["=1+1", "+cmd", "-2+3", "@SUM(A1)", "\tformula", "\rformula"])(
    "neutraliza el prefijo peligroso %j",
    (value) => {
      expect(neutralizeSpreadsheetFormula(value)).toBe(`'${value}`);
    },
  );

  it("conserva valores ordinarios y escapa CSV RFC 4180", () => {
    expect(neutralizeSpreadsheetFormula("Campaña Norte")).toBe("Campaña Norte");
    expect(escapeCsvCell('Texto, con "comillas"')).toBe(
      '"Texto, con ""comillas"""',
    );
  });

  it("genera BOM, CRLF y no mezcla filas", () => {
    expect(
      createCsv([
        ["Código", "Nombre"],
        ["CMP-1", "=malicioso"],
      ]),
    ).toBe("\uFEFFCódigo,Nombre\r\nCMP-1,'=malicioso\r\n");
  });
});
