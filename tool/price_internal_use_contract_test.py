from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]
def read(f):return (root/f).read_text()
class PriceInternalUseContract(unittest.TestCase):
 def test_price_nav_stock_and_price_columns(self):
  s=read('lib/price_backup_screen.dart')+read('lib/price_table.dart')
  for x in ["Còn trong kho","Tất cả","Giá lẻ","Giá sỉ","Có thể bán","Tồn thực tế","StockQuantity.from","FamilyApi.wholesalePrice","retailThresholdMilli","MoneyController"]:
   self.assertIn(x,s)
  self.assertIn("label: 'Bảng giá'",read('lib/family_home.dart'))
 def test_internal_use_atomic_and_protects_reservations(self):
  s=read('lib/v2_api.dart').split('static Future<Map<String,dynamic>> recordInternalUse',1)[1].split('/// Delete a master',1)[0]
  for x in ["FamilyServer.session","FamilyServer.runTransaction","previous['requestKey']==request","availableStock(old)","q>available","internalUseCost","'holds':_holds(old)","tx.update(stock","tx.set(doc,record)","'internalUseRecorded'"]:
   self.assertIn(x,s)
  for x in ["collection('balances')","collection('cashJournal')","collection('orders')","collection('cashFunds')"]:
   self.assertNotIn(x,s)
 def test_reports_include_internal_use_without_revenue(self):
  self.assertIn('supplierReturn-internalUse',read('lib/inventory_report.dart'))
  self.assertIn('r.internalUse',read('lib/inventory_report_screen.dart'))
  self.assertIn("if(kind=='internalUse'){total.internalUse.add(r)",read('lib/business_analytics.dart'))
  self.assertIn("internalUseOnly:true",read('lib/internal_use_screen.dart'))
  self.assertIn("row['kind']=='internalUse'",read('lib/ledger_screen.dart'))
 def test_personal_cost_and_adjusted_profit(self):
  self.assertIn('profit-personalUse',read('lib/business_analytics.dart'))
  for f in ('lib/growth_dashboard.dart','lib/expense_management_screen.dart'):
   for label in ('Gia đình ăn / sử dụng','Biếu tặng người nhà','Lãi còn lại sau sử dụng / biếu'):
    self.assertIn(label,read(f))
  self.assertIn('Giá vốn dự kiến',read('lib/internal_use_screen.dart'))
 def test_compact_table_and_customer_export(self):
  table=read('lib/price_table.dart')
  for x in ['TableBorder.all','TableRow','FlexColumnWidth','onEdit','Kho:']:
   self.assertIn(x,table)
  export=read('lib/price_export.dart')
  self.assertIn('price:r.price(wholesale)',export)
  self.assertIn("note:wholesale?'':r.tierText",export)
  self.assertIn('customerPricesXlsx',export)
  self.assertIn('customerPricesPng',export)
  projection=export.split('List<CustomerPrice> customerPriceRows',1)[1].split('Future<Uint8List>',1)[0]
  for private in ['physical','available','valueVnd','cost']:
   self.assertNotIn(private,projection)
 def test_prices_update_only_price_fields(self):
  s=read('lib/v2_api.dart').split('static Future<void> updateProductPrices',1)[1].split('/// One posted',1)[0]
  self.assertIn("old[k]!=expected[k]",s)
  self.assertIn("tx.update(ref,{'retailVnd':retail,'wholesaleVnd':wholesale",s)
if __name__=='__main__':unittest.main(verbosity=2)
