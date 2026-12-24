// Request only explicitly selected name and phone fields, never the whole address book.
window.familyappContactsAvailable = () => window.isSecureContext &&
  typeof navigator.contacts?.select === 'function';
window.familyappPickContacts = async () => {
  if (!window.familyappContactsAvailable()) return '[]';
  try {
    const contacts = await navigator.contacts.select(['name','tel'], {multiple:false});
    return JSON.stringify(contacts.map(c => ({name: c.name?.[0] || '', phone: (c.tel || []).map(String).join(' / ')})));
  } catch (e) {
    if (e.name === 'AbortError') return '[]';
    throw e;
  }
};
