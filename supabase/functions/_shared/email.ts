// Shared Arabic email identity. Keep markup table-based and essential styles inline.
export const BRAND = {
  navy: "#142F50",
  navyLight: "#214A73",
  charcoal: "#142F50",
  charcoalEnd: "#214A73",
  champagne: "#B89A5A",
  champagneSoft: "#F2EBDD",
  gold: "#80652F", // Accessible gold text on cream/white; identity gold for decoration.
  blue: "#214A73",
  emerald: "#214A73",
  indigo: "#214A73",
  warn: "#9B3B3B",
  ink: "#142F50",
  body: "#46566A",
  muted: "#647184",
  hair: "#E4DECF",
  panel: "#FAF7F0",
  panelLine: "#E4DECF",
  pageBg: "#F2EBDD",
  appName: "شجرة عائلة المحمدعلي",
  tagline: "تطبيق العائلة",
  logoUrl: "https://poxyxsgvzwmnmewytsiw.supabase.co/storage/v1/object/public/brand/email/family-logo-gold-v1.png",
};

// Email clients without web-font support retain legible Arabic fallback fonts.
export const FONT_STACK = "'Alexandria',Tahoma,Arial,sans-serif";

export function escapeHtml(s: string): string {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;").replace(/'/g, "&#039;");
}

/** value is trusted HTML: escape user values before calling. */
export function dataRow(label: string, value: string, opts?: { accent?: string; bold?: boolean }): string {
  return `<tr>
    <td width="38%" class="data-label" style="padding:16px 18px;border-bottom:1px solid ${BRAND.panelLine};color:${BRAND.muted};font-size:12px;line-height:1.8;vertical-align:top;text-align:right">${escapeHtml(label)}</td>
    <td class="data-value" style="padding:16px 18px;border-bottom:1px solid ${BRAND.panelLine};color:${opts?.accent ?? BRAND.ink};font-size:14px;line-height:1.8;font-weight:${opts?.bold || opts?.accent ? 700 : 500};text-align:right;vertical-align:top;overflow-wrap:anywhere;word-break:break-word">${value}</td>
  </tr>`;
}

export function dataTable(rows: string): string {
  return `<table role="presentation" dir="rtl" width="100%" cellpadding="0" cellspacing="0" style="width:100%;table-layout:fixed;border-collapse:collapse;background:${BRAND.panel};margin:24px 0;border-top:2px solid ${BRAND.champagne}">${rows}</table>`;
}

/** text is trusted HTML: escape dynamic user text first. */
export function paragraph(text: string): string {
  return `<p style="margin:0 0 16px;color:${BRAND.body};font-size:14px;line-height:2.1;overflow-wrap:anywhere;word-break:break-word">${text}</p>`;
}

export function quoteBox(text: string, opts?: { label?: string; accent?: string; subtle?: boolean }): string {
  const accent = opts?.accent ?? BRAND.navyLight;
  return `<table role="presentation" dir="rtl" width="100%" cellpadding="0" cellspacing="0" style="table-layout:fixed;margin:22px 0"><tr>
    <td style="padding:20px 22px;border-right:3px solid ${opts?.subtle ? BRAND.hair : accent};background:${opts?.subtle ? "#F5F7FA" : BRAND.panel}">
      ${opts?.label ? `<p style="margin:0 0 12px;color:${BRAND.muted};font-size:11px;font-weight:600;line-height:1.8">${escapeHtml(opts.label)}</p>` : ""}
      <p style="margin:0;color:${opts?.subtle ? BRAND.body : BRAND.ink};font-size:14px;line-height:2.1;white-space:pre-wrap;overflow-wrap:anywhere;word-break:break-word">${escapeHtml(text)}</p>
    </td></tr></table>`;
}

export function note(text: string): string {
  return `<p style="margin:26px 0 0;padding-top:18px;border-top:1px solid ${BRAND.hair};color:${BRAND.muted};font-size:12px;line-height:2;overflow-wrap:anywhere;word-break:break-word">${escapeHtml(text)}</p>`;
}

export function ctaButton(label: string, url: string, accent: string = BRAND.navyLight): string {
  return `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:26px 0 6px"><tr><td bgcolor="${accent}" style="border-radius:8px;background:${accent};text-align:center"><a href="${escapeHtml(url)}" style="display:inline-block;padding:15px 28px;color:#ffffff;font-size:14px;font-weight:600;text-decoration:none;border-radius:8px">${escapeHtml(label)}</a></td></tr></table>`;
}

interface RenderArgs {
  title: string;
  body: string;
  accentColor?: string;
  badge?: string;
  emoji?: string; // Legacy call-site compatibility; no emoji in the visual header.
  preheader?: string;
}

export function renderEmail(args: RenderArgs): string {
  const accent = args.accentColor ?? BRAND.navyLight;
  return `<!doctype html>
<html lang="ar" dir="rtl" xmlns="http://www.w3.org/1999/xhtml">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="X-UA-Compatible" content="IE=edge">
<meta name="color-scheme" content="light"><meta name="supported-color-schemes" content="light">
<title>${escapeHtml(args.title)}</title>
<style>
@font-face{font-family:'Alexandria';font-style:normal;font-weight:400;font-display:swap;src:url(https://fonts.gstatic.com/s/alexandria/v6/UMBCrPdDqW66y0Y2usFeQCH18mulUxBvI9r7TqbH.ttf) format('truetype')}
@font-face{font-family:'Alexandria';font-style:normal;font-weight:500;font-display:swap;src:url(https://fonts.gstatic.com/s/alexandria/v6/UMBCrPdDqW66y0Y2usFeQCH18mulUxBvI9rJTqbH.ttf) format('truetype')}
@font-face{font-family:'Alexandria';font-style:normal;font-weight:600;font-display:swap;src:url(https://fonts.gstatic.com/s/alexandria/v6/UMBCrPdDqW66y0Y2usFeQCH18mulUxBvI9olSabH.ttf) format('truetype')}
@font-face{font-family:'Alexandria';font-style:normal;font-weight:700;font-display:swap;src:url(https://fonts.gstatic.com/s/alexandria/v6/UMBCrPdDqW66y0Y2usFeQCH18mulUxBvI9ocSabH.ttf) format('truetype')}
body,table,td,p,a,h1{font-family:${FONT_STACK}}
table{mso-table-lspace:0pt;mso-table-rspace:0pt}img{border:0;outline:none;text-decoration:none}
@media only screen and (max-width:620px){.outer{padding:18px 10px!important}.pad{padding-left:24px!important;padding-right:24px!important}.hero{padding:30px 24px!important}.email-title{font-size:23px!important}.data-label,.data-value{padding:14px 12px!important}.brand-logo{width:116px!important;height:auto!important}}
</style>
<!--[if mso]><style>body,table,td,p,a,h1{font-family:Tahoma,Arial,sans-serif!important}</style><![endif]-->
</head>
<body style="margin:0;padding:0;background:${BRAND.pageBg};font-family:${FONT_STACK};-webkit-text-size-adjust:100%;text-size-adjust:100%">
<div style="display:none;max-height:0;overflow:hidden;mso-hide:all;font-size:1px;line-height:1px;color:${BRAND.pageBg}">${escapeHtml(args.preheader ?? args.title)}&#8203;&#8203;&#8203;&#8203;</div>
<table role="presentation" dir="rtl" width="100%" cellpadding="0" cellspacing="0" bgcolor="${BRAND.pageBg}"><tr><td align="center" class="outer" style="padding:40px 16px">
<!--[if mso]><table role="presentation" width="600" align="center"><tr><td><![endif]-->
<table role="presentation" dir="rtl" width="600" cellpadding="0" cellspacing="0" style="width:100%;max-width:600px;background:#ffffff;border:1px solid ${BRAND.hair};border-radius:14px;overflow:hidden">
<tr><td height="5" bgcolor="${BRAND.champagne}" style="height:5px;font-size:0;line-height:0">&nbsp;</td></tr>
<tr><td class="hero" align="center" bgcolor="${BRAND.navy}" style="padding:34px 44px 28px;background:${BRAND.navy};text-align:center">
<img class="brand-logo" src="${BRAND.logoUrl}" width="136" height="122" alt="شعار عائلة المحمدعلي" style="display:block;width:136px;height:122px;margin:0 auto;color:${BRAND.champagneSoft};font-size:12px">
<p style="margin:20px 0 0;color:${BRAND.champagneSoft};font-size:14px;font-weight:500;line-height:1.8">${escapeHtml(BRAND.appName)}</p>
</td></tr>
<tr><td bgcolor="${BRAND.navyLight}" style="padding:11px 24px;text-align:center;color:#ffffff;font-size:10px;line-height:1.8">إشعارات العائلة <span style="color:${BRAND.champagne};padding:0 8px">&bull;</span> ${escapeHtml(BRAND.tagline)}</td></tr>
<tr><td class="pad" style="padding:34px 40px 0;text-align:right">
${args.badge ? `<p style="margin:0 0 12px;color:${accent};font-size:11px;font-weight:600;line-height:1.8">${escapeHtml(args.badge)}</p>` : ""}
<h1 class="email-title" style="margin:0;color:${BRAND.ink};font-size:27px;font-weight:700;line-height:1.65;overflow-wrap:anywhere">${escapeHtml(args.title)}</h1>
<table role="presentation" width="36" cellpadding="0" cellspacing="0" style="margin-top:18px"><tr><td height="3" bgcolor="${BRAND.champagne}" style="font-size:0;line-height:0;height:3px">&nbsp;</td></tr></table>
</td></tr>
<tr><td class="pad" style="padding:22px 40px 34px;text-align:right;overflow-wrap:anywhere">${args.body}</td></tr>
<tr><td class="pad" bgcolor="${BRAND.panel}" style="padding:23px 40px;border-top:1px solid ${BRAND.hair};text-align:center">
<p style="margin:0 0 7px;color:${BRAND.ink};font-size:12px;font-weight:600;line-height:1.9">${escapeHtml(BRAND.appName)}</p>
<p style="margin:0;color:${BRAND.muted};font-size:10px;line-height:2">رسالة تلقائية من تطبيق العائلة</p>
</td></tr></table>
<!--[if mso]></td></tr></table><![endif]-->
<p style="margin:18px 0 0;color:${BRAND.muted};font-size:10px;line-height:1.8">العائلة تجمعنا</p>
</td></tr></table>
</body></html>`;
}
