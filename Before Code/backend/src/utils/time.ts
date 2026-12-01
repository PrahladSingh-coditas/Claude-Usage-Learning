export const HOUR_MS = 3_600_000;

/** expected checkout = actual arrival + visit duration. */
export function computeExpectedCheckout(actualCheckIn: Date, durationHours: number): Date {
  return new Date(actualCheckIn.getTime() + durationHours * HOUR_MS);
}

export function isOverdue(
  v: { status: string; expectedCheckOutFinal: Date | null },
  now: Date = new Date(),
): boolean {
  return v.status === 'CHECKED_IN' && !!v.expectedCheckOutFinal && v.expectedCheckOutFinal.getTime() < now.getTime();
}

/** True when a re-alert is due: never alerted, or last alert older than the repeat window. */
export function alertDue(lastAlertAt: Date | null, now: Date, repeatMinutes: number): boolean {
  return !lastAlertAt || now.getTime() - lastAlertAt.getTime() >= repeatMinutes * 60_000;
}

export function dayRange(date: Date): { start: Date; end: Date } {
  const start = new Date(date);
  start.setHours(0, 0, 0, 0);
  const end = new Date(start);
  end.setDate(end.getDate() + 1);
  return { start, end };
}
