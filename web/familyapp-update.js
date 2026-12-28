// Read release metadata only; never auto-reload a user who may be entering a receipt.
window.familyappAvailableVersion = async function () {
  try {
    const url = new URL('familyapp-version.json', document.baseURI);
    url.searchParams.set('t', String(Date.now()));
    const response = await fetch(url, {cache: 'no-store', credentials: 'same-origin'});
    if (!response.ok) return '';
    const info = await response.json();
    return typeof info.version === 'string' && /^\d+\.\d+\.\d+$/.test(info.version) ? info.version + (typeof info.revision === 'string' && /^[a-zA-Z0-9-]+$/.test(info.revision) ? '+' + info.revision : '') : '';
  } catch (_) { return ''; }
};
window.familyappReload = function () { window.location.reload(); };
