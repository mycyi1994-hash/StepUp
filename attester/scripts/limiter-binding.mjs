// 배포 대상 파일에서 이름과 종류가 같은 바인딩에 들어 있는지 확인한다.
export function checkLimiterBinding(config) {
  const matches = config.split(/^\[\[unsafe\.bindings\]\]\s*$/m).slice(1)
    .map(part => part.split(/^\[/m)[0])
    .filter(part => /^\s*name\s*=\s*"RATE_LIMITER"\s*$/m.test(part))
  if (matches.length !== 1 || !/^\s*type\s*=\s*"ratelimit"\s*$/m.test(matches[0])) {
    throw new Error('요청 수 제한 설정을 확인해 주세요')
  }
}
