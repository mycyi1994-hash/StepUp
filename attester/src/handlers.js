import { verifyMessage, isAddress } from 'viem'
import { DISTRIBUTOR_ABI, SNEAKERS_ABI, SNEAKERS_V3_ABI } from './chain.js'
import { HttpError } from './supabase.js'
import { releasesOnV3 } from './catalog.js'
import {
  CLAIM_TYPES,
  RELEASE_TYPES,
  claimDomain,
  releaseDomain,
  claimMessage,
  releaseMessage,
  walletLinkMessage,
  iosProfileMessage,
} from './typed.js'

/**
 * 사용자 요청 두 가지. 둘 다 로그인한 사람만, 둘 다 서버가 먼저 허락한 것만 한다.
 *
 *   POST /v2/wallet/link          지갑 서명을 확인하고 서버에 지갑을 붙인다
 *   POST /v2/wallet/link-request  같은 일 — 로그인 토큰 대신 앱이 받은 일회용 확인 번호로(지갑 앱 브라우저용)
 *   POST /v2/ops/:id/execute      서버가 예약한 꺼내기 · 보너스 발행을 서명하고,
 *                                 가스비를 대신 내서 체인에 보낸다
 *
 * 금액 · 신발 스탯 · 받는 지갑은 전부 서버(attester_op_payload)에서 온다. 요청 본문에서
 * 받는 것은 작업 번호뿐이다.
 *
 * deps 로 Supabase · 체인을 받는다 — 테스트에서 가짜를 넣는다.
 */

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export async function linkWallet(request, env, deps) {
  const user = await deps.getUser(env, request)
  if (await deps.limitUser?.(env, user.id)) throw new HttpError(429, '요청이 너무 많습니다. 잠시 뒤에 다시 해 주세요')
  const body = await request.json().catch(() => null)
  return finishLink(env, deps, user.id, body)
}

/**
 * 앱이 지갑 앱의 브라우저로 넘긴 연결 요청(2026-10-18) — 로그인 토큰 없이 계정 번호 + 확인 번호로 붙인다.
 *
 * 확인 번호는 로그인한 앱만 받는다(wallet_link_challenge, 10분 · 한 번만). 서명은 "그 계정 + 그 번호" 문장이어야 하고,
 * 서버는 번호가 그 계정에 막 준 것인지 다시 본다. 그래서 지갑 브라우저에 로그인 토큰을 넘기지 않아도 된다.
 */
export function linkWalletRequest(request, env, deps) {
  return signedLinkRequest(request, env, deps, 'wallet')
}

// 서명 목적은 워커의 경로가 정한다. 앱의 주소 확인으로는 가스 지급이나 웹 지갑 등록을 하지 않는다.
export function linkIosProfile(request, env, deps) {
  return signedLinkRequest(request, env, deps, 'ios-profile')
}

async function signedLinkRequest(request, env, deps, purpose) {
  const body = await request.json().catch(() => null)
  const user = String(body?.user ?? '')
  if (!UUID.test(user)) throw new HttpError(400, '요청이 올바르지 않습니다')
  if (await deps.limitUser?.(env, user)) throw new HttpError(429, '요청이 너무 많습니다. 잠시 뒤에 다시 해 주세요')
  return finishLink(env, deps, user.toLowerCase(), body, purpose)
}

async function finishLink(env, deps, userId, body, purpose = 'wallet') {
  const address = String(body?.address ?? '')
  const nonce = String(body?.nonce ?? '')
  const signature = String(body?.signature ?? '')
  if (!isAddress(address) || !/^[0-9a-f]{32}$/.test(nonce) || !/^0x[0-9a-fA-F]+$/.test(signature)) {
    throw new HttpError(400, '요청이 올바르지 않습니다')
  }

  const message = purpose === 'ios-profile' ? iosProfileMessage(userId, nonce) : walletLinkMessage(userId, nonce)
  const ok = await verifyMessage({ address, message, signature })
  if (!ok) throw new HttpError(400, '지갑 서명이 맞지 않습니다')

  const args = { p_user: userId, p_address: address, p_nonce: nonce }
  if (purpose === 'ios-profile') {
    const linked = await deps.rpc(env, 'attester_ios_profile_link', args)
    if (typeof linked !== 'boolean') throw new HttpError(502, '주소 확인 결과를 받지 못했습니다')
    return { ok: true }
  }
  const first = await deps.rpc(env, 'attester_wallet_link', args)

  // 새 지갑에 가스 조금 — 앱으로 넣기(deposit)는 사용자가 직접 보내는 거래라서.
  // 계정의 첫 지갑에만, 이미 가스가 있는 지갑에는 보내지 않는다(주소를 바꿔 가며 빼 가지
  // 못하게). 테스트넷에서만 켠다(DRIP_WEI).
  // 가스비 보내기가 실패해도 지갑 연결은 이미 끝났다 — 오류로 돌려주지 않는다.
  // 꺼내기 가스비를 낼 몫(DRIP_WEI × 20)은 남겨 둔다 — 새 계정을 많이 만들어 비우지 못하게.
  let drip = null
  const dripWei = BigInt(env.DRIP_WEI ?? '0')
  if (dripWei > 0n && first === true) {
    try {
      const c = deps.clients(env)
      const [balance, reserve] = await Promise.all([
        c.publicClient.getBalance({ address }),
        c.publicClient.getBalance({ address: c.relayer.account.address }),
      ])
      if (balance < dripWei && reserve > dripWei * 20n) {
        drip = await c.relayer.sendTransaction({ to: address, value: dripWei })
      }
    } catch (e) {
      console.error('drip failed', e?.message)
    }
  }
  return { ok: true, address: address.toLowerCase(), drip }
}

export async function executeOp(request, env, deps, opId) {
  if (!UUID.test(opId)) throw new HttpError(400, '작업 번호가 올바르지 않습니다')
  const user = await deps.getUser(env, request)
  if (await deps.limitUser?.(env, user.id)) throw new HttpError(429, '요청이 너무 많습니다. 잠시 뒤에 다시 해 주세요')

  // 서버가 주인 확인 · 상태 · 유효 시간 · 정지 스위치를 모두 본다
  const rows = await deps.rpc(env, 'attester_op_payload', { p_op: opId, p_user: user.id })
  const p = Array.isArray(rows) ? rows[0] : rows
  if (!p) throw new HttpError(409, '서명할 수 없는 작업입니다')

  const c = deps.clients(env)
  let tx
  if (p.kind === 'SUP_WITHDRAW') {
    const day = await c.publicClient.readContract({
      address: c.addresses.distributor,
      abi: DISTRIBUTOR_ABI,
      functionName: 'currentDay',
    })
    const message = claimMessage(p, day)
    const signature = await c.attester.signTypedData({
      domain: claimDomain(c.chain.id, c.addresses.distributor),
      types: CLAIM_TYPES,
      primaryType: 'Claim',
      message,
    })
    tx = await submit(c, c.addresses.distributor, DISTRIBUTOR_ABI, 'claim', [message, signature])
  } else {
    // v3 로: 금고로 발행된 v3 신발(토큰 1000001~)을 꺼낼 때, 새 도감 모델(0045 — v2 도감에 없다)을 처음 꺼내거나
    // 지갑 선물로 발행할 때. 예전 52종을 처음 꺼내는 신발 · 보너스 발행은 그대로 v2 로 발행한다
    const v3 = releasesOnV3(p)
    if (v3 && !c.addresses.sneakersV3) throw new HttpError(503, '아직 준비 중입니다')
    const address = v3 ? c.addresses.sneakersV3 : c.addresses.sneakers
    const message = releaseMessage(p)
    const signature = await c.sneakerSigner.signTypedData({
      domain: releaseDomain(c.chain.id, address, v3 ? '3' : '2'),
      types: RELEASE_TYPES,
      primaryType: 'Release',
      message,
    })
    tx = await submit(c, address, v3 ? SNEAKERS_V3_ABI : SNEAKERS_ABI, 'release', [message, signature])
  }

  // 거래는 이미 나갔다. 서버에 적기가 실패해도 성공으로 돌려준다 — 이벤트가 들어오면
  // 서버가 확정하고, 다시 보내기를 눌러도 체인이 두 번 받지 않는다(아래 submit 참고).
  try {
    await deps.rpc(env, 'attester_op_submitted', { p_op: opId, p_tx: tx })
  } catch (e) {
    console.error('op_submitted failed', opId, e?.message)
  }
  // 아직 "완료"가 아니다. 확정 블록이 지나고 이벤트를 서버가 받아야 완료다.
  return { ok: true, status: 'SUBMITTED', tx }
}

/** 이미 체인에서 쓰인 작업 번호 — 앞선 요청의 거래가 나갔다. 다시 보낼 것이 없다. */
const ALREADY_SENT = new Set(['SessionAlreadyClaimed', 'OpAlreadyUsed'])

/** 사용자에게 보일 거절 이유. 목록에 없는 것은 오류 이름 그대로. */
const REVERT_TEXT = {
  PayoutCapReached: '오늘 체인에서 내보낼 수 있는 양이 찼습니다. 내일 다시 해 주세요',
  DailyBudgetExceeded: '오늘 체인에서 내보낼 수 있는 양이 찼습니다. 내일 다시 해 주세요',
  DailyMintCapReached: '오늘 체인에서 만들 수 있는 신발 수가 찼습니다. 내일 다시 해 주세요',
  DailyReleaseCapReached: '오늘 체인으로 보낼 수 있는 신발 수가 찼습니다. 내일 다시 해 주세요',
  ClaimExpired: '서명 시간이 지났습니다. 처음부터 다시 해 주세요',
  ReleaseExpired: '서명 시간이 지났습니다. 처음부터 다시 해 주세요',
  EnforcedPause: '체인 작업이 잠시 멈춰 있습니다',
  PoolExhausted: '보상 풀이 부족합니다. 잠시 뒤에 다시 해 주세요',
}

/** viem 오류에서 컨트랙트가 되돌린 오류 이름을 찾는다 */
export function revertName(e) {
  const found = typeof e?.walk === 'function' ? e.walk((x) => x?.data?.errorName) : null
  return found?.data?.errorName ?? e?.cause?.data?.errorName ?? null
}

/** 같은 번호(nonce)를 두 요청이 잡았을 때 노드가 내는 말 */
export const NONCE_CLASH = /nonce too low|nonce has already been used|replacement transaction underpriced|invalid nonce/i
/**
 * 노드가 이 거래를 이미 받아 두었다 — 번호 충돌이 아니라 같은 거래를 또 보낸 것이다(앞선 보내기가 나갔다).
 * 새 번호로 다시 보내면 체인이 되돌릴 두 번째 거래에 가스만 쓰고, 그 거래 번호가 제출 기록으로 남는다.
 */
export const ALREADY_KNOWN = /already known/i
const NONCE_RETRIES = 3
/** 다시 보내기 전 기다림 — 늘어나는 간격에 흔들림을 더한다 */
export const nonceBackoffMs = (attempt, rand = Math.random) => 700 * (attempt + 1) + Math.floor(rand() * 600)

/** 먼저 시뮬레이션해서 되돌아갈 거래는 보내지 않는다(가스 낭비 · 이유를 사용자에게). */
async function submit(c, address, abi, functionName, args) {
  let request
  try {
    ;({ request } = await c.publicClient.simulateContract({
      account: c.relayer.account,
      address,
      abi,
      functionName,
      args,
    }))
  } catch (e) {
    const name = revertName(e)
    if (ALREADY_SENT.has(name)) {
      throw new HttpError(409, '이미 체인에 보낸 작업입니다. 확정되면 결과가 보입니다')
    }
    if (name && REVERT_TEXT[name]) throw new HttpError(409, REVERT_TEXT[name])
    // RPC 의 원문 오류(주소 · 값이 섞인다)는 사용자에게 돌려주지 않고 워커 기록에만(2026-11-24 보안 점검)
    console.error('simulate rejected', name ?? e?.shortMessage)
    throw new HttpError(409, name ? `체인이 거절했습니다: ${name}` : '체인이 거절했습니다. 잠시 뒤에 다시 해 주세요')
  }
  // 보내는 키 하나를 여러 요청이 함께 쓴다. 다른 요청과 같은 번호(nonce)를 잡았으면 새 번호로 다시
  // 보낸다 — 동시에 몰리면 한 번으로는 모자라서, 조금씩 다른 간격으로 세 번까지(서로 또 부딪치지 않게).
  for (let attempt = 0; ; attempt++) {
    try {
      return await c.relayer.writeContract(request)
    } catch (e) {
      const msg = String(e?.details ?? e?.shortMessage ?? e?.message ?? '')
      if (ALREADY_KNOWN.test(msg)) throw new HttpError(409, '이미 체인에 보낸 작업입니다. 확정되면 결과가 보입니다')
      if (attempt < NONCE_RETRIES && NONCE_CLASH.test(msg)) {
        await new Promise((r) => setTimeout(r, nonceBackoffMs(attempt)))
        continue
      }
      console.error('send rejected', e?.shortMessage)
      throw new HttpError(409, '체인이 거절했습니다. 잠시 뒤에 다시 해 주세요')
    }
  }
}
