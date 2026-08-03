param(
  [string]$OutputRoot = ""
)

$ErrorActionPreference = "Stop"
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if (-not $OutputRoot) {
  $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
  $OutputRoot = Join-Path $projectRoot "artifacts\backups\$stamp"
}
$resolvedOutput = [System.IO.Path]::GetFullPath($OutputRoot)
$allowedRoot = [System.IO.Path]::GetFullPath(
  (Join-Path $projectRoot "artifacts\backups")
)
if (-not $resolvedOutput.StartsWith($allowedRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
  throw "Backup target must stay inside $allowedRoot"
}

$databaseContainer = "supabase_db_1_Sword_Evolution"
$storageContainer = "supabase_storage_1_Sword_Evolution"
$running = docker ps --format "{{.Names}}"
if ($running -notcontains $databaseContainer -or $running -notcontains $storageContainer) {
  throw "Local Supabase database and storage containers must be running"
}

New-Item -ItemType Directory -Path $resolvedOutput -Force | Out-Null
$containerDump = "/tmp/campaign-control-$([guid]::NewGuid().ToString('N')).dump"
$databaseDump = Join-Path $resolvedOutput "database.dump"
$storageBackup = Join-Path $resolvedOutput "storage"
$storageRestore = Join-Path $resolvedOutput "storage-restore-verification"
$restoreDatabase = "restore_verify_$((Get-Date).ToString('yyyyMMddHHmmss'))"

docker exec $databaseContainer pg_dump -Fc --no-owner --no-privileges `
  --schema=public --schema=app_private --schema=auth --schema=storage `
  --schema=extensions --schema=supabase_migrations `
  -U postgres -d postgres -f $containerDump
if ($LASTEXITCODE -ne 0) { throw "Database backup failed" }
docker cp "${databaseContainer}:$containerDump" $databaseDump
if ($LASTEXITCODE -ne 0) { throw "Database backup copy failed" }

docker cp "${storageContainer}:/mnt" $storageBackup
if ($LASTEXITCODE -ne 0) { throw "Object backup failed" }
Copy-Item -LiteralPath $storageBackup -Destination $storageRestore -Recurse

try {
  docker exec $databaseContainer createdb -U postgres -T template0 $restoreDatabase
  if ($LASTEXITCODE -ne 0) { throw "Restore database creation failed" }
  docker exec $databaseContainer psql -U postgres -d $restoreDatabase `
    -v ON_ERROR_STOP=1 -c "drop schema public cascade;"
  if ($LASTEXITCODE -ne 0) { throw "Restore database preparation failed" }
  docker cp $databaseDump "${databaseContainer}:/tmp/restore.dump"
  docker exec $databaseContainer pg_restore --exit-on-error --no-owner `
    --no-privileges -U postgres -d $restoreDatabase /tmp/restore.dump
  if ($LASTEXITCODE -ne 0) { throw "Database restore failed" }

  $tableCount = docker exec $databaseContainer psql -U postgres `
    -d $restoreDatabase -Atc `
    "select count(*) from information_schema.tables where table_schema='public';"
  if ([int]$tableCount -lt 20) {
    throw "Restored database has an unexpected public table count: $tableCount"
  }
}
finally {
  docker exec $databaseContainer dropdb -U postgres --if-exists $restoreDatabase
}

$sourceHashes = @(Get-ChildItem -LiteralPath $storageBackup -File -Recurse |
  ForEach-Object {
    "$($_.FullName.Substring($storageBackup.Length))|$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
  })
$restoredHashes = @(Get-ChildItem -LiteralPath $storageRestore -File -Recurse |
  ForEach-Object {
    "$($_.FullName.Substring($storageRestore.Length))|$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
  })
if (Compare-Object $sourceHashes $restoredHashes) {
  throw "Object restore hash verification failed"
}

$evidence = [ordered]@{
  created_at_utc = (Get-Date).ToUniversalTime().ToString("o")
  database_dump = $databaseDump
  database_restore_verified = $true
  public_table_count = [int]$tableCount
  storage_backup = $storageBackup
  storage_restore_verified = $true
  storage_object_count = $sourceHashes.Count
}
$evidence | ConvertTo-Json | Set-Content -LiteralPath (
  Join-Path $resolvedOutput "verification.json"
) -Encoding utf8
$evidence | ConvertTo-Json
