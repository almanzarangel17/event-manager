"use client";

import Image from "next/image";
import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useState } from "react";

import { createClient } from "@/infrastructure/supabase/client";

type MfaFormProps = {
  nextPath: string;
};

function imageSource(qrCode: string) {
  const normalized = qrCode.trim();
  return normalized.startsWith("<svg")
    ? `data:image/svg+xml;charset=utf-8,${encodeURIComponent(normalized)}`
    : normalized;
}

export function MfaForm({ nextPath }: MfaFormProps) {
  const router = useRouter();
  const [factorId, setFactorId] = useState<string>();
  const [qrCode, setQrCode] = useState<string>();
  const [code, setCode] = useState("");
  const [error, setError] = useState<string>();
  const [busy, setBusy] = useState(true);

  useEffect(() => {
    let active = true;

    async function prepareFactor() {
      const supabase = createClient();
      const { data: assurance } =
        await supabase.auth.mfa.getAuthenticatorAssuranceLevel();

      if (assurance?.currentLevel === "aal2") {
        router.replace(nextPath);
        return;
      }

      const { data: factors, error: listError } =
        await supabase.auth.mfa.listFactors();
      const verified = factors?.totp.find(
        (factor) => factor.status === "verified",
      );

      if (!active) return;

      if (listError) {
        setError("No fue posible consultar el segundo factor.");
        setBusy(false);
        return;
      }

      if (verified) {
        setFactorId(verified.id);
        setBusy(false);
        return;
      }

      const incompleteTotpFactors =
        factors?.all.filter(
          (factor) =>
            factor.factor_type === "totp" && factor.status === "unverified",
        ) ?? [];

      for (const factor of incompleteTotpFactors) {
        const { error: cleanupError } = await supabase.auth.mfa.unenroll({
          factorId: factor.id,
        });
        if (cleanupError) {
          setError("No fue posible reiniciar el enrolamiento MFA.");
          setBusy(false);
          return;
        }
      }

      const { data: enrollment, error: enrollError } =
        await supabase.auth.mfa.enroll({
          factorType: "totp",
          friendlyName: "Control de campañas",
        });

      if (!active) return;

      if (enrollError || !enrollment) {
        setError("No fue posible iniciar el enrolamiento MFA.");
        setBusy(false);
        return;
      }

      setFactorId(enrollment.id);
      setQrCode(imageSource(enrollment.totp.qr_code));
      setBusy(false);
    }

    void prepareFactor();

    return () => {
      active = false;
    };
  }, [nextPath, router]);

  async function verify(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();

    if (!factorId || !/^\d{6}$/.test(code)) {
      setError("Escribe el código de seis dígitos.");
      return;
    }

    setBusy(true);
    setError(undefined);
    const supabase = createClient();
    const { error: verifyError } = await supabase.auth.mfa.challengeAndVerify({
      factorId,
      code,
    });

    if (verifyError) {
      setError("El código no es válido o ya venció.");
      setBusy(false);
      return;
    }

    await supabase.auth.refreshSession();
    router.replace(nextPath);
    router.refresh();
  }

  return (
    <form
      className="mt-8 space-y-5 rounded-xl border border-slate-800 bg-slate-900 p-6"
      onSubmit={verify}
    >
      {qrCode ? (
        <div>
          <p className="mb-4 text-sm text-slate-300">
            Escanea este código con una aplicación autenticadora.
          </p>
          <Image
            alt="Código QR para configurar MFA"
            className="rounded-lg bg-white p-3"
            height={220}
            src={qrCode}
            unoptimized
            width={220}
          />
        </div>
      ) : (
        <p className="text-sm text-slate-300">
          Escribe el código generado por tu aplicación autenticadora.
        </p>
      )}

      <label className="block">
        <span className="text-sm text-slate-300">Código temporal</span>
        <input
          autoComplete="one-time-code"
          className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 tracking-[0.35em]"
          disabled={busy}
          inputMode="numeric"
          maxLength={6}
          onChange={(event) =>
            setCode(event.target.value.replace(/\D/g, "").slice(0, 6))
          }
          pattern="\d{6}"
          required
          value={code}
        />
      </label>

      {error ? (
        <p className="rounded-lg border border-rose-800 bg-rose-950 p-3 text-sm text-rose-200">
          {error}
        </p>
      ) : null}

      <button
        className="rounded-lg bg-sky-500 px-4 py-2 font-medium text-slate-950 disabled:cursor-wait disabled:opacity-60"
        disabled={busy || !factorId}
        type="submit"
      >
        {busy ? "Preparando…" : "Verificar segundo factor"}
      </button>
    </form>
  );
}
