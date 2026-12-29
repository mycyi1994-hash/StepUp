import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createHash, randomBytes } from 'node:crypto'
import {
  PACKAGE, classify, importChallengeKey, issueChallenge, requestHash, validChallenge,
} from '../../supabase/functions/play-attest/policy.mjs'

const now = Date.UTC(2026, 11, 29)
const version = 33
const user = 'synthetic-user'
const cert = randomBytes(32).toString('base64url')
const key = await importChallengeKey(randomBytes(32).toString('base64url'))
const challenge = await issueChallenge(key, user, version, now)
const request = {
  requestHash: await requestHash(version, challenge),
  requestPackageName: PACKAGE, timestampMillis: String(now),
}
const identity = {
  appRecognitionVerdict: 'PLAY_RECOGNIZED', certificateSha256Digest: [cert + '='],
  packageName: PACKAGE, versionCode: String(version),
}
const observe = (req = request, app = identity, time = now) =>
  classify({ requestDetails: req, appIntegrity: app }, version, challenge, [cert], time)

test('fresh challenge is bound to the authenticated user, version and expiry', async () => {
  assert.notEqual(challenge, await issueChallenge(key, user, version, now))
  assert.equal(await validChallenge(key, user, version, challenge, now), true)
  assert.equal(await validChallenge(key, 'someone-else', version, challenge, now), false)
  assert.equal(await validChallenge(key, user, 34, challenge, now), false)
  assert.equal(await validChallenge(key, user, version, challenge, now + 120001), false)
  assert.equal(await validChallenge(key, user, version, challenge, now - 20000), false)
  assert.equal(await validChallenge(key, user, version, null, now), false)
})

test('Android request material matches verification without personal data', async () => {
  assert.equal(request.requestHash, createHash('sha256')
    .update('stepup-play-v1|com.stepup.android|run-upload|33|' + challenge).digest('base64url'))
  assert.equal(await observe(), 'recognized')
})

test('different package, binding or timestamp never yields a matched observation', async () => {
  for (const changes of [
    { requestPackageName: 'example.invalid' }, { requestHash: '' }, { timestampMillis: undefined },
    { timestampMillis: String(now + 10001) }, { timestampMillis: String(now - 300000) },
  ]) assert.equal(await observe({ ...request, ...changes }), 'unbound')
  assert.equal(await observe(request, identity, now + 121000), 'unbound')
})

test('identity includes Play signer, package, version and recognition', async () => {
  for (const changes of [
    { packageName: 'example.invalid' }, { certificateSha256Digest: [] },
    { versionCode: '999' }, { appRecognitionVerdict: 'UNRECOGNIZED_VERSION' },
  ]) assert.equal(await observe(request, { ...identity, ...changes }), 'other')
  assert.equal(await observe(request, { appRecognitionVerdict: 'UNEVALUATED' }), 'unavailable')
})
