// Verifying what the App Store signs: a StoreKit 2 transaction or renewal info arrives as a JWS
// whose `x5c` header carries the certificate chain that signed it. It is Apple's only if that chain
// ends at Apple's root, its intermediate and leaf carry the marker extensions Apple puts on them,
// every certificate was valid when the payload was signed, and the leaf's key signed this exact
// payload. These are the checks Apple's own App Store Server Library makes, without its online
// revocation check -- which needs the App Store Server API's credentials, so a paid team (#92).
import * as x509 from "npm:@peculiar/x509@1.12.3";

const APPLE_INTERMEDIATE_MARKER = "1.2.840.113635.100.6.2.1";
const APPLE_LEAF_MARKER = "1.2.840.113635.100.6.11.1";
const ES256 = { name: "ECDSA", namedCurve: "P-256", hash: "SHA-256" } as const;

export class SignedPayloadError extends Error {}

export interface VerifyOptions {
  /** The DER bytes of the one root the chain must end at -- Apple Root CA - G3 in production. */
  trustedRoot: Uint8Array;
  /** Accept a payload whose own `environment` is "Xcode" without checking its chain. Xcode's
   * StoreKit testing signs with a certificate made on the developer's Mac, which can never chain
   * to Apple, so this is the only way local testing reaches the server at all. Never set it on a
   * deployed project: anyone could then sign themselves a subscription. */
  allowXcode: boolean;
}

function base64urlDecode(text: string): Uint8Array<ArrayBuffer> {
  const base64 = text.replaceAll("-", "+").replaceAll("_", "/");
  const padded = base64 + "=".repeat((4 - base64.length % 4) % 4);
  try {
    return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
  } catch {
    throw new SignedPayloadError("not base64url");
  }
}

function decodeJSON(part: string): Record<string, unknown> {
  try {
    const value = JSON.parse(new TextDecoder().decode(base64urlDecode(part)));
    if (typeof value !== "object" || value === null || Array.isArray(value)) throw new Error();
    return value;
  } catch {
    throw new SignedPayloadError("not a JSON object");
  }
}

function parseCertificate(base64: unknown): x509.X509Certificate {
  if (typeof base64 !== "string") throw new SignedPayloadError("x5c entry is not a string");
  try {
    return new x509.X509Certificate(Uint8Array.from(atob(base64), (c) => c.charCodeAt(0)));
  } catch {
    throw new SignedPayloadError("x5c entry is not a certificate");
  }
}

function sameBytes(a: ArrayBuffer, b: Uint8Array): boolean {
  const bytes = new Uint8Array(a);
  return bytes.length === b.length && bytes.every((byte, i) => byte === b[i]);
}

/** Returns the payload Apple signed, or throws `SignedPayloadError` for anything it can't vouch
 * for. */
export async function verifySignedPayload(
  jws: string,
  options: VerifyOptions,
): Promise<Record<string, unknown>> {
  const parts = jws.split(".");
  if (parts.length !== 3) throw new SignedPayloadError("not a compact JWS");
  const [encodedHeader, encodedPayload, encodedSignature] = parts;
  const header = decodeJSON(encodedHeader);
  const payload = decodeJSON(encodedPayload);

  if (options.allowXcode && payload.environment === "Xcode") return payload;

  if (header.alg !== "ES256") throw new SignedPayloadError("not ES256");
  const x5c = header.x5c;
  if (!Array.isArray(x5c) || x5c.length !== 3) {
    throw new SignedPayloadError("x5c is not a three-certificate chain");
  }
  const [leaf, intermediate, root] = x5c.map(parseCertificate);

  if (!sameBytes(root.rawData, options.trustedRoot)) {
    throw new SignedPayloadError("chain does not end at the trusted root");
  }

  // As Apple's library does offline: valid when signed, not necessarily now, since a transaction
  // StoreKit hands the app may have been signed under a leaf that has since been rotated out.
  if (typeof payload.signedDate !== "number") throw new SignedPayloadError("no signedDate");
  const signedAt = new Date(payload.signedDate);
  for (const cert of [leaf, intermediate, root]) {
    if (signedAt < cert.notBefore || signedAt > cert.notAfter) {
      throw new SignedPayloadError("a certificate was not valid when the payload was signed");
    }
  }

  if (!intermediate.getExtension(APPLE_INTERMEDIATE_MARKER) || !leaf.getExtension(APPLE_LEAF_MARKER)) {
    throw new SignedPayloadError("chain lacks Apple's marker extensions");
  }

  const chainHolds =
    await root.verify({ signatureOnly: true }) &&
    await intermediate.verify({ publicKey: root, signatureOnly: true }) &&
    await leaf.verify({ publicKey: intermediate, signatureOnly: true });
  if (!chainHolds) throw new SignedPayloadError("chain signatures do not hold");

  const leafKey = await leaf.publicKey.export(ES256, ["verify"]);
  const signatureHolds = await crypto.subtle.verify(
    ES256,
    leafKey,
    base64urlDecode(encodedSignature),
    new TextEncoder().encode(`${encodedHeader}.${encodedPayload}`),
  );
  if (!signatureHolds) throw new SignedPayloadError("payload signature does not hold");

  return payload;
}
