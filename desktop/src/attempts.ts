/** Whether something that failed may be tried again by itself: at most `most` times in `within` milliseconds, so what always fails ends up in front of the person. */
export function attempts(most = 3, within = 60_000, now: () => number = Date.now) {
  let made: number[] = [];
  return () => {
    made = made.filter((at) => now() - at < within);
    if (made.length >= most) return false;
    made.push(now());
    return true;
  };
}
