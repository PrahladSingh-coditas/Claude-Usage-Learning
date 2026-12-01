import 'dotenv/config';
import path from 'path';

function required(name: string, fallback?: string): string {
  const v = process.env[name] ?? fallback;
  if (v === undefined || v === '') throw new Error(`Missing required env var ${name}`);
  return v;
}

const num = (name: string, fallback: number) => {
  const n = Number(process.env[name] ?? fallback);
  return Number.isFinite(n) && n > 0 ? n : fallback;
};

export const config = {
  port: num('PORT', 4000),
  frontendOrigin: process.env.FRONTEND_ORIGIN ?? 'http://localhost:5173',
  jwtSecret: required('JWT_SECRET', process.env.NODE_ENV === 'test' ? 'test-secret' : undefined),
  jwtExpiresIn: process.env.JWT_EXPIRES_IN ?? '12h',
  uploadDir: path.resolve(process.env.UPLOAD_DIR ?? './uploads'),
  overdueScanSeconds: num('OVERDUE_SCAN_SECONDS', 60),
  alertRepeatMinutes: num('ALERT_REPEAT_MINUTES', 10),
  alertChannel: (process.env.ALERT_CHANNEL ?? 'SMS').toUpperCase() as 'SMS' | 'WHATSAPP' | 'BOTH',
  alertFallbackPhone: process.env.ALERT_FALLBACK_PHONE ?? '',
  defaultCountryCode: process.env.DEFAULT_COUNTRY_CODE ?? '+91',
  twilio: {
    accountSid: process.env.TWILIO_ACCOUNT_SID ?? '',
    authToken: process.env.TWILIO_AUTH_TOKEN ?? '',
    smsFrom: process.env.TWILIO_SMS_FROM ?? '',
    whatsappFrom: process.env.TWILIO_WHATSAPP_FROM ?? '',
  },
};
