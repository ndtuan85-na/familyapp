// Request only explicitly selected name and phone fields, never the whole address book.
window.familyappContactsAvailable = () => window.isSecureContext &&
  typeof navigator.contacts?.select === 'function';
window.familyappPickContacts = async () => {
  if (!window.familyappContactsAvailable()) return '[]';
  try {
    const contacts = await navigator.contacts.select(['name','tel'], {multiple:false});
    return JSON.stringify(contacts.flatMap(c => (c.tel?.length ? c.tel : ['']).map(phone =>
      ({name: c.name?.[0] || '', phone: String(phone || '')}))));
  } catch (e) {
    if (e.name === 'AbortError') return '[]';
    throw e;
  }
};
