import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import {
  FORM_TOKEN_LIFETIME_SECONDS,
  formTokenIsValid,
  mintFormToken,
} from "./form_token.ts";

const SECRET = "report-form-secret-for-tests";
const SUBJECT = "share:q8Zr3mKx_1-vYb2NcT0pLw9hUe4sJdAf";
const IP = "203.0.113.1";
const ISSUED = new Date("2026-10-20T12:00:00Z");

function later(seconds: number): Date {
  return new Date(ISSUED.getTime() + seconds * 1000);
}

Deno.test("a token minted for a subject and IP is valid for them, for a day", async () => {
  const token = await mintFormToken(SECRET, SUBJECT, IP, ISSUED);
  assert(await formTokenIsValid(SECRET, token, SUBJECT, IP, ISSUED));
  assert(
    await formTokenIsValid(
      SECRET,
      token,
      SUBJECT,
      IP,
      later(FORM_TOKEN_LIFETIME_SECONDS),
    ),
  );
  assertEquals(FORM_TOKEN_LIFETIME_SECONDS, 24 * 60 * 60);
});

Deno.test("a token older than a day is refused", async () => {
  const token = await mintFormToken(SECRET, SUBJECT, IP, ISSUED);
  assert(
    !(await formTokenIsValid(
      SECRET,
      token,
      SUBJECT,
      IP,
      later(FORM_TOKEN_LIFETIME_SECONDS + 1),
    )),
  );
});

Deno.test("a token is refused for another subject, another IP, or under another secret", async () => {
  const token = await mintFormToken(SECRET, SUBJECT, IP, ISSUED);
  assert(
    !(await formTokenIsValid(SECRET, token, `${SUBJECT}/x`, IP, ISSUED)),
  );
  assert(
    !(await formTokenIsValid(SECRET, token, "profile:kaisu", IP, ISSUED)),
  );
  assert(
    !(await formTokenIsValid(SECRET, token, SUBJECT, "203.0.113.2", ISSUED)),
  );
  assert(
    !(await formTokenIsValid("another-secret", token, SUBJECT, IP, ISSUED)),
  );
});

Deno.test("a token can't be moved to another time, or forged", async () => {
  const token = await mintFormToken(SECRET, SUBJECT, IP, ISSUED);
  const [issuedAt, mac] = token.split(".");
  const backdated = `${Number(issuedAt) + 3600}.${mac}`;
  assert(
    !(await formTokenIsValid(SECRET, backdated, SUBJECT, IP, later(3600))),
  );
  for (
    const forged of [
      "",
      "garbage",
      `${issuedAt}.`,
      `.${mac}`,
      `${issuedAt}.${mac}x`,
      `${issuedAt}.${"A".repeat(mac.length)}`,
      `x${issuedAt}.${mac}`,
      `${issuedAt}.${mac}.${mac}`,
    ]
  ) {
    assert(
      !(await formTokenIsValid(SECRET, forged, SUBJECT, IP, ISSUED)),
      forged,
    );
  }
});

Deno.test("a token from the future -- beyond a little clock skew -- is refused", async () => {
  const token = await mintFormToken(SECRET, SUBJECT, IP, later(3600));
  assert(!(await formTokenIsValid(SECRET, token, SUBJECT, IP, ISSUED)));
});

Deno.test("an empty secret mints nothing that verifies", async () => {
  const token = await mintFormToken("", SUBJECT, IP, ISSUED);
  assert(!(await formTokenIsValid("", token, SUBJECT, IP, ISSUED)));
});

Deno.test("two pages fetched at different times carry different tokens", async () => {
  assertNotEquals(
    await mintFormToken(SECRET, SUBJECT, IP, ISSUED),
    await mintFormToken(SECRET, SUBJECT, IP, later(1)),
  );
});
