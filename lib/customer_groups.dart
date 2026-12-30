// One group policy shared by forms, delivery lists, Excel and copy.
const unassignedCustomerGroup = 'Chưa phân nhóm';
const defaultCustomerGroups = ['Khu A','Khu B','Khu xạ trị','Ngoại viện',unassignedCustomerGroup];
String normalizeCustomerGroup(dynamic value) {
  final name = (value ?? '').toString().trim().replaceAll(RegExp(r'\s+'), ' ');
  if(name.isEmpty) return unassignedCustomerGroup;
  for(final g in defaultCustomerGroups) {
    if(g.toLowerCase()==name.toLowerCase())return g;
  }
  return name;
}
String customerGroup(Map? data) => normalizeCustomerGroup(data?['group'] ?? data?['counterpartyGroup']);
int compareCustomerGroups(String a,String b) {
  int rank(String x) {
    if(x==unassignedCustomerGroup)return 999;
    final i=defaultCustomerGroups.indexOf(x);
    return i<0?100:i;
  }
  final r=rank(a).compareTo(rank(b));
  return r!=0?r:a.toLowerCase().compareTo(b.toLowerCase());
}
List<String> customerGroups(Iterable<Map> rows) =>
    {...defaultCustomerGroups,...rows.map(customerGroup)}.toList()..sort(compareCustomerGroups);
String activeCustomerGroup(Map? customer, Map order) {
  if(customer!=null && customer.containsKey('group'))return customerGroup(customer);
  return customerGroup(order);
}
String saleCustomerGroup(Map customer,Map order) {
  if(order['status']!='pending' && order.containsKey('counterpartyGroup'))return customerGroup(order);
  return activeCustomerGroup(customer,order);
}
/// A deliberate edit must not overwrite a newer change made by the other phone.
String resolveCustomerGroup(Map current,String? expected,String? requested) {
  final actual=customerGroup(current);
  if(expected==null||requested==null)return actual;
  final next=normalizeCustomerGroup(requested);
  if(next.length>60)throw StateError('Nhóm khách tối đa 60 ký tự.');
  if(actual!=normalizeCustomerGroup(expected)&&actual!=next)throw StateError('Nhóm khách vừa được thay đổi trên máy khác. Mở lại để cập nhật.');
  return next;
}
