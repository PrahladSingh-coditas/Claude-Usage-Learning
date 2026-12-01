import { z } from 'zod';
import { verhoeffValid } from './verhoeff';

/** Strips spaces/dashes and an optional +91 / 91 / 0 prefix; returns 10 digits or null. */
export function normalizeIndianMobile(input: string): string | null {
  let s = input.replace(/[\s-]/g, '');
  if (s.startsWith('+91')) s = s.slice(3);
  else if (s.length === 12 && s.startsWith('91')) s = s.slice(2);
  else if (s.length === 11 && s.startsWith('0')) s = s.slice(1);
  return /^[6-9]\d{9}$/.test(s) ? s : null;
}

export function normalizeAadhar(input: string): string {
  return input.replace(/[\s-]/g, '');
}

export function isValidAadhar(input: string): boolean {
  const s = normalizeAadhar(input);
  return /^[2-9]\d{11}$/.test(s) && verhoeffValid(s);
}

const mobile = (label: string) =>
  z
    .string({ error: `${label} is required` })
    .transform((v, ctx) => {
      const n = normalizeIndianMobile(v);
      if (!n) {
        ctx.addIssue({ code: 'custom', message: `${label} must be a valid 10-digit Indian mobile number` });
        return z.NEVER;
      }
      return n;
    });

const name = (label: string) =>
  z
    .string({ error: `${label} is required` })
    .trim()
    .min(2, `${label} must be at least 2 characters`)
    .max(100, `${label} is too long`);

const dateField = (label: string) =>
  z
    .string({ error: `${label} is required` })
    .refine((v) => !Number.isNaN(Date.parse(v)), `${label} must be a valid date-time`)
    .transform((v) => new Date(v));

const aadhar = z
  .string({ error: 'Aadhar number is required' })
  .refine(isValidAadhar, 'Aadhar number must be a valid 12-digit number')
  .transform((v) => normalizeAadhar(v));

const duration = z.coerce
  .number({ error: 'Duration (hours) is required' })
  .min(0.25, 'Duration must be at least 0.25 hours')
  .max(12, 'Duration cannot exceed 12 hours');

export const MAX_PAST_MINUTES = 15;

const baseFields = {
  visitorName: name('Visitor name'),
  visitorMobile: mobile('Visitor mobile'),
  aadharNumber: aadhar,
  interviewerName: name('Interviewer name'),
  interviewerPhone: mobile('Interviewer phone'),
  expectedCheckIn: dateField('Expected check-in'),
  expectedCheckOut: dateField('Expected check-out'),
  durationHours: duration,
};

function crossChecks(
  v: { expectedCheckIn?: Date; expectedCheckOut?: Date },
  ctx: z.RefinementCtx,
  checkPast: boolean,
  now = new Date(),
) {
  if (v.expectedCheckIn && v.expectedCheckOut && v.expectedCheckOut <= v.expectedCheckIn) {
    ctx.addIssue({ code: 'custom', path: ['expectedCheckOut'], message: 'Expected check-out must be after check-in' });
  }
  if (checkPast && v.expectedCheckIn && v.expectedCheckIn.getTime() < now.getTime() - MAX_PAST_MINUTES * 60_000) {
    ctx.addIssue({ code: 'custom', path: ['expectedCheckIn'], message: 'Expected check-in cannot be in the past' });
  }
}

export const createVisitSchema = z
  .object(baseFields)
  .superRefine((v, ctx) => crossChecks(v, ctx, true));

export const updateVisitSchema = z
  .object(baseFields)
  .partial()
  .superRefine((v, ctx) => crossChecks(v, ctx, true));

export const loginSchema = z.object({
  email: z.string().trim().toLowerCase().email(),
  password: z.string().min(1),
});

export const createUserSchema = z.object({
  name: name('Name'),
  email: z.string().trim().toLowerCase().email(),
  password: z.string().min(8, 'Password must be at least 8 characters').max(100),
  role: z.enum(['TA', 'GUARD', 'ADMIN']),
  phone: z.string().optional().transform((v) => (v ? normalizeIndianMobile(v) : null)),
});

export const updateUserSchema = z.object({
  name: name('Name').optional(),
  phone: z.string().optional().transform((v) => (v ? normalizeIndianMobile(v) : v)),
  isActive: z.boolean().optional(),
  password: z.string().min(8, 'Password must be at least 8 characters').max(100).optional(),
  role: z.enum(['TA', 'GUARD', 'ADMIN']).optional(),
});

export const rejectSchema = z.object({
  reason: z.string().trim().min(3, 'Please give a reason').max(300),
});

export const checkInSchema = z.object({
  arrivedAt: z.string().optional(),
});
