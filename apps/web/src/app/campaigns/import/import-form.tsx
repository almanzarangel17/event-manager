"use client";

import { useActionState } from "react";

import {
  commitCampaignImport,
  previewCampaignImport,
  type ImportState,
} from "@/app/campaigns/import/actions";

const initialState: ImportState = {
  imported: 0,
  message: "",
  results: [],
  rows: [],
};

export function CampaignImportForm() {
  const [preview, previewAction, previewPending] = useActionState(
    previewCampaignImport,
    initialState,
  );
  const [commit, commitAction, commitPending] = useActionState(
    commitCampaignImport,
    initialState,
  );
  const state = commit.message ? commit : preview;
  const errorRows = state.results.filter((result) => result.errors.length);
  const report = [
    "fila,errores",
    ...errorRows.map(
      (result) =>
        `${result.rowNumber},"${result.errors.join("; ").replaceAll('"', '""')}"`,
    ),
  ].join("\r\n");

  return (
    <div className="grid gap-6">
      <form action={previewAction} className="floating-panel import-card">
        <label>
          <strong>Archivo piloto</strong>
          <span>CSV UTF-8 o XLSX, máximo 2 MiB y 200 filas.</span>
          <input accept=".csv,.xlsx" name="file" required type="file" />
        </label>
        <button
          className="primary-action"
          disabled={previewPending}
          type="submit"
        >
          {previewPending ? "Validando…" : "Validar y previsualizar"}
        </button>
      </form>

      {state.message ? <p className="form-notice">{state.message}</p> : null}

      {preview.rows.length ? (
        <section className="floating-panel import-card">
          <h2>Vista previa</h2>
          <p>
            {preview.rows.length} filas válidas de {preview.results.length}.
          </p>
          <form action={commitAction}>
            <input
              name="payload"
              type="hidden"
              value={JSON.stringify(preview.rows)}
            />
            <button
              className="primary-action"
              disabled={commitPending}
              type="submit"
            >
              {commitPending ? "Importando…" : "Importar filas válidas"}
            </button>
          </form>
        </section>
      ) : null}

      {state.results.length ? (
        <section className="floating-panel import-card">
          <div className="panel-heading">
            <h2>Reporte por fila</h2>
            {errorRows.length ? (
              <a
                className="quiet-action"
                download="errores-importacion.csv"
                href={`data:text/csv;charset=utf-8,${encodeURIComponent(report)}`}
              >
                Descargar errores
              </a>
            ) : null}
          </div>
          <div className="import-results">
            {state.results.map((result) => (
              <p
                data-error={Boolean(result.errors.length) || undefined}
                key={result.rowNumber}
              >
                <strong>Fila {result.rowNumber}</strong>
                <span>
                  {result.errors.length ? result.errors.join("; ") : "Válida"}
                </span>
              </p>
            ))}
          </div>
        </section>
      ) : null}
    </div>
  );
}
