// Observation only. No device labels or user identifiers leave the verifier.
export const PACKAGE = 'com.stepup.android'
const WINDOW_MS = 120_000
const SKEW_MS = 10_000
const bytes = value => new TextEncoder().encode(value)
const base64url = buffer => btoa(String.fromCharCode(...new Uint8Array(buffer)))
  .replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '')
const material = (version, challenge) => `stepup-play-v1|${PACKAGE}|run-upload|${version}|${challenge}`

export function importChallengeKey(secret) {
  if (bytes(secret).length < 32) throw new Error('Invalid configuration')
  return crypto.subtle.importKey('raw', bytes(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify'])
}

export async function issueChallenge(key, userId, version, now = Date.now()) {
  const random = base64url(crypto.getRandomValues(new Uint8Array(24)))
  const header = `${now}.${random}`
  const signature = await crypto.subtle.sign('HMAC', key, bytes(material(version, header) + '|' + userId))
  return header + '.' + base64url(signature)
}

export async function validChallenge(key, userId, version, challenge, now = Date.now()) {
  if (typeof challenge !== 'string' || !/^\d{13}\.[a-zA-Z0-9_-]{32}\.[a-zA-Z0-9_-]{43}$/.test(challenge)) return false
  const [issued, nonce, tag] = challenge.split('.')
  if (Number(issued) > now + SKEW_MS || now - Number(issued) > WINDOW_MS) return false
  const raw = Uint8Array.from(atob(tag.replaceAll('-', '+').replaceAll('_', '/') + '='), c => c.charCodeAt(0))
  if (base64url(raw) !== tag) return false
  return crypto.subtle.verify('HMAC', key, raw, bytes(material(version, issued + '.' + nonce) + '|' + userId))
}

export async function requestHash(version, challenge) {
  return base64url(await crypto.subtle.digest('SHA-256', bytes(material(version, challenge))))
}

export async function classify(payload, version, challenge, certificates, now = Date.now()) {
  const details = payload?.requestDetails
  const issued = Number(challenge.split('.')[0])
  const timestamp = Number(details?.timestampMillis)
  if (!Number.isSafeInteger(timestamp) || !Number.isSafeInteger(issued) ||
      timestamp < issued - SKEW_MS || timestamp > now + SKEW_MS ||
      now - timestamp > WINDOW_MS || now - issued > WINDOW_MS ||
      details.requestPackageName !== PACKAGE ||
      details.requestHash !== await requestHash(version, challenge)) return 'unbound'
  const app = payload?.appIntegrity
  if (!app || app.appRecognitionVerdict === 'UNEVALUATED') return 'unavailable'
  if (app.appRecognitionVerdict !== 'PLAY_RECOGNIZED' ||
      app.packageName !== PACKAGE || app.versionCode !== String(version) ||
      !Array.isArray(app.certificateSha256Digest) ||
      !app.certificateSha256Digest.some(c => typeof c === 'string' && certificates.includes(c.replace(/=$/, '')))) {
    return 'other'
  }
  return 'recognized'
}
