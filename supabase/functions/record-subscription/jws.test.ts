import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import * as x509 from "npm:@peculiar/x509@1.12.3";
import { SignedPayloadError, verifySignedPayload } from "./jws.ts";

// A certificate chain shaped like Apple's -- root, then an intermediate and a leaf carrying the
// marker extensions Apple's own server library checks for -- but issued here, so a test can sign
// whatever it likes and choose which root the verifier trusts.

const EC = { name: "ECDSA", namedCurve: "P-256", hash: "SHA-256" } as const;
const APPLE_INTERMEDIATE_MARKER = "1.2.840.113635.100.6.2.1";
const APPLE_LEAF_MARKER = "1.2.840.113635.100.6.11.1";
const SIGNED_AT = Date.UTC(2026, 9, 12, 12);
const VALID_FROM = new Date(SIGNED_AT - 365 * 86_400_000);
const VALID_TO = new Date(SIGNED_AT + 365 * 86_400_000);

interface Chain {
  root: x509.X509Certificate;
  intermediate: x509.X509Certificate;
  leaf: x509.X509Certificate;
  leafKey: CryptoKey;
}

function marker(oid: string): x509.Extension {
  return new x509.Extension(oid, false, new Uint8Array([0x05, 0x00]));
}

async function makeChain(
  { leafMarker = true, leafValidTo = VALID_TO }: { leafMarker?: boolean; leafValidTo?: Date } = {},
): Promise<Chain> {
  const rootKeys = await crypto.subtle.generateKey(EC, true, ["sign", "verify"]);
  const root = await x509.X509CertificateGenerator.createSelfSigned({
    serialNumber: "01",
    name: "CN=Test Root",
    notBefore: VALID_FROM,
    notAfter: VALID_TO,
    signingAlgorithm: EC,
    keys: rootKeys,
    extensions: [new x509.BasicConstraintsExtension(true, undefined, true)],
  });
  const intermediateKeys = await crypto.subtle.generateKey(EC, true, ["sign", "verify"]);
  const intermediate = await x509.X509CertificateGenerator.create({
    serialNumber: "02",
    subject: "CN=Test Intermediate",
    issuer: root.subject,
    notBefore: VALID_FROM,
    notAfter: VALID_TO,
    signingAlgorithm: EC,
    publicKey: intermediateKeys.publicKey,
    signingKey: rootKeys.privateKey,
    extensions: [
      new x509.BasicConstraintsExtension(true, 0, true),
      marker(APPLE_INTERMEDIATE_MARKER),
    ],
  });
  const leafKeys = await crypto.subtle.generateKey(EC, true, ["sign", "verify"]);
  const leaf = await x509.X509CertificateGenerator.create({
    serialNumber: "03",
    subject: "CN=Test Leaf",
    issuer: intermediate.subject,
    notBefore: VALID_FROM,
    notAfter: leafValidTo,
    signingAlgorithm: EC,
    publicKey: leafKeys.publicKey,
    signingKey: intermediateKeys.privateKey,
    extensions: leafMarker ? [marker(APPLE_LEAF_MARKER)] : [],
  });
  return { root, intermediate, leaf, leafKey: leafKeys.privateKey };
}

function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_")
    .replace(/=+$/, "");
}

function base64(der: ArrayBuffer): string {
  return btoa(String.fromCharCode(...new Uint8Array(der)));
}

async function sign(
  payload: Record<string, unknown>,
  chain: Chain,
  { alg = "ES256" }: { alg?: string } = {},
): Promise<string> {
  const header = {
    alg,
    x5c: [chain.leaf, chain.intermediate, chain.root].map((cert) => base64(cert.rawData)),
  };
  const encode = (value: unknown) => base64url(new TextEncoder().encode(JSON.stringify(value)));
  const signingInput = `${encode(header)}.${encode(payload)}`;
  const signature = await crypto.subtle.sign(
    EC,
    chain.leafKey,
    new TextEncoder().encode(signingInput),
  );
  return `${signingInput}.${base64url(new Uint8Array(signature))}`;
}

const PAYLOAD = { environment: "Sandbox", signedDate: SIGNED_AT, productId: "monthly" };

function trusting(chain: Chain, allowXcode = false) {
  return { trustedRoot: new Uint8Array(chain.root.rawData), allowXcode };
}

Deno.test("a payload signed by a leaf that chains to the trusted root is returned", async () => {
  const chain = await makeChain();
  const payload = await verifySignedPayload(await sign(PAYLOAD, chain), trusting(chain));
  assertEquals(payload, PAYLOAD);
});

Deno.test("a chain that ends anywhere but the trusted root is refused", async () => {
  const apple = await makeChain();
  const forger = await makeChain();
  await assertRejects(
    async () => await verifySignedPayload(await sign(PAYLOAD, forger), trusting(apple)),
    SignedPayloadError,
  );
});

Deno.test("a payload changed after signing is refused", async () => {
  const chain = await makeChain();
  const [header, , signature] = (await sign(PAYLOAD, chain)).split(".");
  const forged = base64url(
    new TextEncoder().encode(JSON.stringify({ ...PAYLOAD, productId: "annual" })),
  );
  await assertRejects(
    () => verifySignedPayload(`${header}.${forged}.${signature}`, trusting(chain)),
    SignedPayloadError,
  );
});

Deno.test("a leaf without Apple's App Store marker is refused", async () => {
  const chain = await makeChain({ leafMarker: false });
  await assertRejects(
    async () => await verifySignedPayload(await sign(PAYLOAD, chain), trusting(chain)),
    SignedPayloadError,
  );
});

Deno.test("a leaf that had expired when the payload was signed is refused", async () => {
  const chain = await makeChain({ leafValidTo: new Date(SIGNED_AT - 1000) });
  await assertRejects(
    async () => await verifySignedPayload(await sign(PAYLOAD, chain), trusting(chain)),
    SignedPayloadError,
  );
});

Deno.test("anything but ES256 is refused", async () => {
  const chain = await makeChain();
  await assertRejects(
    async () => await verifySignedPayload(await sign(PAYLOAD, chain, { alg: "none" }), trusting(chain)),
    SignedPayloadError,
  );
});

Deno.test("something that isn't a JWS at all is refused", async () => {
  const chain = await makeChain();
  await assertRejects(
    () => verifySignedPayload("not-a-jws", trusting(chain)),
    SignedPayloadError,
  );
});

// Xcode's StoreKit testing signs with a certificate made on the developer's own Mac, which can
// never chain to Apple's root.
const XCODE_PAYLOAD = { ...PAYLOAD, environment: "Xcode" };

Deno.test("an Xcode-environment payload is accepted without its chain only where Xcode is allowed", async () => {
  const apple = await makeChain();
  const xcode = await makeChain();
  const jws = await sign(XCODE_PAYLOAD, xcode);
  assertEquals(await verifySignedPayload(jws, trusting(apple, true)), XCODE_PAYLOAD);
  await assertRejects(() => verifySignedPayload(jws, trusting(apple, false)), SignedPayloadError);
});

Deno.test("allowing Xcode never lets an unchained payload claim another environment", async () => {
  const apple = await makeChain();
  const forger = await makeChain();
  await assertRejects(
    async () => await verifySignedPayload(await sign(PAYLOAD, forger), trusting(apple, true)),
    SignedPayloadError,
  );
});
