import { X509Certificate } from "node:crypto";
import { Buffer } from "node:buffer";
import { decodeProtectedHeader, importX509, compactVerify } from "jose";

/**
 * Verifica una compra de StoreKit 2 (Transaction.jwsRepresentation) sin llamar a Apple:
 * la firma la hace Apple con una cadena de certificados que termina en Apple Root CA - G3.
 */

// Apple Root CA - G3 (https://www.apple.com/certificateauthority/AppleRootCA-G3.cer)
// SHA-256: 63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79
const APPLE_ROOT_G3 =
  "MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBSb290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtfTjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySrMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gAMGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM6BgD56KyKA==";

// Extensiones de Apple que marcan el certificado de firma del App Store y su intermedio.
// Sin esto, un certificado de desarrollador (que también cuelga de G3) podría firmar compras falsas.
const OID_LEAF = new Uint8Array([0x06, 0x0a, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x0b, 0x01]); // 1.2.840.113635.100.6.11.1
const OID_INTERMEDIATE = new Uint8Array([0x06, 0x0a, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x02, 0x01]); // 1.2.840.113635.100.6.2.1

const PRO_PRODUCTS = ["co.kuki.pro.monthly", "co.kuki.pro.yearly"];

export async function isProTransaction(env: Env, jws: string): Promise<boolean> {
  try {
    const { x5c, alg } = decodeProtectedHeader(jws);
    if (alg !== "ES256" || !x5c || x5c.length !== 3 || x5c[2] !== APPLE_ROOT_G3) return false;

    const [leaf, intermediate, root] = x5c.map((b) => new X509Certificate(Buffer.from(b, "base64")));
    const now = Date.now();
    for (const c of [leaf, intermediate]) {
      if (now < Date.parse(c.validFrom) || now > Date.parse(c.validTo)) return false;
    }
    if (!intermediate.checkIssued(leaf) || !leaf.verify(intermediate.publicKey)) return false;
    if (!root.checkIssued(intermediate) || !intermediate.verify(root.publicKey)) return false;
    if (!contains(leaf.raw, OID_LEAF) || !contains(intermediate.raw, OID_INTERMEDIATE)) return false;

    const key = await importX509(leaf.toString(), "ES256");
    const { payload } = await compactVerify(jws, key);
    const t = JSON.parse(new TextDecoder().decode(payload)) as {
      bundleId?: string; productId?: string; expiresDate?: number; revocationDate?: number;
    };
    return t.bundleId === env.APPLE_BUNDLE_ID
      && PRO_PRODUCTS.includes(t.productId ?? "")
      && !t.revocationDate
      && (t.expiresDate ?? 0) > now;
  } catch {
    return false;
  }
}

function contains(haystack: Uint8Array, needle: Uint8Array): boolean {
  outer: for (let i = 0; i <= haystack.length - needle.length; i++) {
    for (let j = 0; j < needle.length; j++) if (haystack[i + j] !== needle[j]) continue outer;
    return true;
  }
  return false;
}
