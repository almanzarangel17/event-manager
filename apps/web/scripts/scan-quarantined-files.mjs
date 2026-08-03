import { createClient } from "@supabase/supabase-js";

import { scanWithClam } from "./lib/clamav.mjs";

const required = [
  "NEXT_PUBLIC_SUPABASE_URL",
  "SUPABASE_SERVICE_ROLE_KEY",
  "CLAMAV_HOST",
  "CLAMAV_PORT",
];
for (const name of required) {
  if (!process.env[name]) throw new Error(`Missing ${name}`);
}

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY,
  { auth: { autoRefreshToken: false, persistSession: false } },
);

const { data: files, error } = await supabase
  .from("files")
  .select("id, storage_bucket, storage_path")
  .eq("upload_status", "uploaded")
  .eq("analysis_status", "quarantined")
  .order("created_at")
  .limit(10);
if (error) throw new Error(`Unable to list quarantine: ${error.code}`);

let scanned = 0;
for (const file of files ?? []) {
  const { data, error: downloadError } = await supabase.storage
    .from(file.storage_bucket)
    .download(file.storage_path);
  if (downloadError || !data) {
    console.error(
      JSON.stringify({ event: "scan_download_failed", fileId: file.id }),
    );
    continue;
  }
  try {
    const result = await scanWithClam(
      Buffer.from(await data.arrayBuffer()),
      process.env.CLAMAV_HOST,
      Number(process.env.CLAMAV_PORT),
    );
    const { error: completeError } = await supabase.rpc(
      "complete_file_analysis",
      {
        p_details: result.details,
        p_file_id: file.id,
        p_status: result.status,
      },
    );
    if (completeError) {
      throw new Error(`Analysis update failed: ${completeError.code}`);
    }
    scanned += 1;
    console.log(
      JSON.stringify({
        event: "file_scanned",
        fileId: file.id,
        status: result.status,
      }),
    );
  } catch (scanError) {
    console.error(
      JSON.stringify({
        event: "file_scan_failed",
        fileId: file.id,
        message: scanError instanceof Error ? scanError.message : "unknown",
      }),
    );
  }
}

console.log(JSON.stringify({ event: "scan_batch_complete", scanned }));
