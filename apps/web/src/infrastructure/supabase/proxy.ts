import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";

import { parsePublicEnv } from "@/lib/env";
import { consumeRateLimit } from "@/modules/security/rate-limit";
import { requestId } from "@/modules/security/request-context";

const protectedPrefixes = [
  "/dashboard",
  "/admin",
  "/campaigns",
  "/changes",
  "/catalog",
  "/mfa",
  "/notifications",
];
const anonymousOnlyPrefixes = ["/login", "/forgot-password"];

function matchesPrefix(pathname: string, prefixes: string[]) {
  return prefixes.some(
    (prefix) => pathname === prefix || pathname.startsWith(`${prefix}/`),
  );
}

export async function updateSession(request: NextRequest) {
  const currentRequestId = requestId(request.headers.get("x-request-id"));
  const requestHeaders = new Headers(request.headers);
  requestHeaders.set("x-request-id", currentRequestId);
  let response = NextResponse.next({
    request: { headers: requestHeaders },
  });
  const env = parsePublicEnv({
    NEXT_PUBLIC_SUPABASE_URL: process.env.NEXT_PUBLIC_SUPABASE_URL,
    NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:
      process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
  });

  const supabase = createServerClient(
    env.NEXT_PUBLIC_SUPABASE_URL,
    env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll();
        },
        setAll(cookiesToSet) {
          for (const { name, value } of cookiesToSet) {
            request.cookies.set(name, value);
          }

          response = NextResponse.next({
            request: { headers: requestHeaders },
          });
          response.headers.set("X-Request-Id", currentRequestId);

          for (const { name, value, options } of cookiesToSet) {
            response.cookies.set(name, value, options);
          }
        },
      },
    },
  );

  const { data } = await supabase.auth.getClaims();
  const claims = data?.claims;
  const isAuthenticated = Boolean(claims?.sub);
  const { pathname } = request.nextUrl;

  if (
    isAuthenticated &&
    ["GET", "HEAD"].includes(request.method) &&
    matchesPrefix(pathname, protectedPrefixes)
  ) {
    const limit = await consumeRateLimit({
      identifier: String(claims?.sub),
      operation: "read.default",
      requestId: currentRequestId,
      scope: "identity",
    });
    if (!limit.allowed) {
      return NextResponse.json(
        { error: "rate_limited", requestId: currentRequestId },
        {
          status: 429,
          headers: {
            "Retry-After": String(limit.retryAfterSeconds),
            "X-RateLimit-Limit": String(limit.limit),
            "X-RateLimit-Remaining": "0",
            "X-Request-Id": currentRequestId,
          },
        },
      );
    }
  }

  if (["POST", "PUT", "PATCH", "DELETE"].includes(request.method)) {
    const origin = request.headers.get("origin");
    const forwardedHost =
      request.headers.get("x-forwarded-host") ?? request.headers.get("host");
    const forwardedProto =
      request.headers.get("x-forwarded-proto") ??
      request.nextUrl.protocol.slice(0, -1);
    const expectedOrigin = forwardedHost
      ? `${forwardedProto}://${forwardedHost}`
      : request.nextUrl.origin;

    if (!origin || origin !== expectedOrigin) {
      return NextResponse.json(
        { error: "invalid_origin", requestId: currentRequestId },
        {
          status: 403,
          headers: { "X-Request-Id": currentRequestId },
        },
      );
    }

    const forwardedFor = request.headers.get("x-forwarded-for");
    const clientIp = forwardedFor?.split(",")[0]?.trim() || "unknown";
    let operation: string | null = null;
    let scope: "identity" | "ip" = "identity";
    let identifier = String(claims?.sub ?? "");
    if (pathname === "/login") {
      operation = "auth.login";
      scope = "ip";
      identifier = clientIp;
    } else if (pathname === "/forgot-password") {
      operation = "auth.password_reset";
      scope = "ip";
      identifier = clientIp;
    } else if (isAuthenticated) {
      operation = "mutation.default";
    }

    if (operation && identifier) {
      const limit = await consumeRateLimit({
        identifier,
        operation,
        requestId: currentRequestId,
        scope,
      });
      if (!limit.allowed) {
        return NextResponse.json(
          { error: "rate_limited", requestId: currentRequestId },
          {
            status: 429,
            headers: {
              "Retry-After": String(limit.retryAfterSeconds),
              "X-RateLimit-Limit": String(limit.limit),
              "X-RateLimit-Remaining": "0",
              "X-Request-Id": currentRequestId,
            },
          },
        );
      }
    }
  }

  if (!isAuthenticated && matchesPrefix(pathname, protectedPrefixes)) {
    const url = request.nextUrl.clone();
    url.pathname = "/login";
    url.search = "";
    url.searchParams.set("error", "authentication_required");
    const redirectResponse = NextResponse.redirect(url);
    redirectResponse.headers.set("X-Request-Id", currentRequestId);
    return redirectResponse;
  }

  if (isAuthenticated && matchesPrefix(pathname, anonymousOnlyPrefixes)) {
    const url = request.nextUrl.clone();
    url.pathname = "/dashboard";
    url.search = "";
    const redirectResponse = NextResponse.redirect(url);
    redirectResponse.headers.set("X-Request-Id", currentRequestId);
    return redirectResponse;
  }

  response.headers.set("X-Request-Id", currentRequestId);
  return response;
}
