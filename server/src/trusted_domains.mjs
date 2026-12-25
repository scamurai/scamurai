// Official domains of organisations that scam SMS impersonate most in Israel.
// A link to one of these hosts (or a subdomain) is "safe" unless Safe
// Browsing lists it.
//
// Rules for adding an entry:
// - Only a domain the organisation itself owns and that only it can publish
//   on. Never a platform where anyone can host a page or a redirect
//   (google.com, sites.google.com, github.io, replit.app, bit.ly, wix...).
// - Check the domain on the organisation's own website first, and say in the
//   PR where you checked it.
export const TRUSTED_DOMAINS = Object.freeze([
  // Government (covers gov.il services such as btl.gov.il and taxes.gov.il)
  'gov.il',
  // Postal service and transport
  'israelpost.co.il',
  'kvish6.co.il',
  'pango.co.il',
  // Banks
  'leumi.co.il',
  'bankhapoalim.co.il',
  'discountbank.co.il',
  'mizrahi-tefahot.co.il',
  'fibi.co.il',
  // Credit cards
  'isracard.co.il',
  'max.co.il',
  'cal-online.co.il',
  // Health funds
  'clalit.co.il',
  'maccabi4u.co.il',
  'meuhedet.co.il',
  'leumit.co.il',
  // Utilities and phone companies
  'iec.co.il',
  'bezeq.co.il',
  'cellcom.co.il',
  'partner.co.il',
  'pelephone.co.il',
  'hot.net.il',
  // Academia
  'technion.ac.il',
]);

// Narrow entries for verified first-party endpoints. Sibling hosts must be
// reviewed independently, since they may delegate to tracking platforms.
export const TRUSTED_HOSTS = Object.freeze([
  'ksp.co.il',
  'dsdoc.ksp.co.il',
  'www.mercantile.co.il',
]);
