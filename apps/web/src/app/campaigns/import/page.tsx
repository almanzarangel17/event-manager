import { CampaignImportForm } from "@/app/campaigns/import/import-form";

export default function CampaignImportPage() {
  return (
    <main>
      <header className="dashboard-heading">
        <div>
          <p className="eyebrow">Carga controlada</p>
          <h1>Importar campañas</h1>
          <p>
            Valida asociaciones, fechas y montos antes de escribir en la base.
          </p>
        </div>
      </header>
      <CampaignImportForm />
    </main>
  );
}
