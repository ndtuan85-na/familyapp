"""Static regression guard: creation and delivery must remain separate UI actions.
This is not a Flutter runtime test. Ledger integration is covered by emulator smoke.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
CREATE = (ROOT / "lib/v2_screen.dart").read_text()
DELIVERY = (ROOT / "lib/sales_delivery_screen.dart").read_text()
REPORT = (ROOT / "lib/sales_report.dart").read_text()
API = (ROOT / "lib/v2_api.dart").read_text()

class SaleWorkflowContract(unittest.TestCase):
    def test_create_only_queues_creation(self):
        form = CREATE.split("class _BookkeepingState", 1)[1].split("class CloudAccessRequiredScreen", 1)[0]
        self.assertIn(".queueAndSync('createOrder', payload", form)
        self.assertNotIn("queueOrderAction(", form)
        self.assertNotIn("FamilyApi.confirmOrder(", form)
        self.assertNotIn("soldNow", form)
        self.assertIn("'Lưu đơn hàng'", form)

    def test_separate_confirmation_and_filtering(self):
        self.assertIn("filter = widget.pendingOnly ? SaleFilter.pending : widget.initialFilter", DELIVERY)
        self.assertIn("SaleFilter.pending", DELIVERY)
        self.assertIn("sync.queueOrderAction(confirm ? 'confirmOrder' : 'cancelOrder'", DELIVERY)
        self.assertIn("onPressed: enabled ? () => _action([row], confirm: true) : null", DELIVERY)
        self.assertIn("'Xác nhận đã giao'", DELIVERY)
        self.assertIn("SaleFilter.delivered => 'Đã giao'", REPORT)
        self.assertIn("SaleFilter.pending => pending", REPORT)
        self.assertIn("SaleFilter.delivered => delivered", REPORT)
        self.assertIn("salesCsv(rows", DELIVERY)

    def test_create_route_has_fixed_kind_and_no_second_menu(self):
        form = CREATE.split("class _BookkeepingState", 1)[1].split("class CloudAccessRequiredScreen", 1)[0]
        self.assertIn("required this.initialKind", CREATE)
        self.assertIn("late final String kind = widget.initialKind", form)
        self.assertNotIn("SegmentedButton", form)
        self.assertNotIn("OrderManagementScreen(", form)
        self.assertIn("kind == 'purchase' ? 'Nhập hàng' : 'Bán hàng'", form)

    def test_every_entry_point_selects_explicit_kind_and_order(self):
        home = (ROOT / "lib/family_home.dart").read_text()
        legacy = (ROOT / "lib/screens.dart").read_text()
        for source in (home, legacy, CREATE):
            self.assertNotIn("BookkeepingScreen()", source)
            self.assertNotIn("OrderManagementScreen()", source)
        actions = home.split("Widget _quickActions()", 1)[1].split("Widget _overview()", 1)[0]
        self.assertLess(actions.index("'Nhập hàng'"), actions.index("'Bán hàng'"))
        overview = home.split("Widget _overview()", 1)[1].split("Widget _orders()", 1)[0]
        orders = home.split("Widget _orders()", 1)[1].split("Widget _inventory()", 1)[0]
        for section in (overview, orders):
            self.assertLess(section.index("_tile('Phiếu nhập'"), section.index("_tile('Đơn bán & giao hàng'"))
        dashboard = home.split("class _OverviewDataState", 1)[1]
        self.assertLess(dashboard.index("Text('Phiếu nhập'"), dashboard.index("Text('Đơn bán & giao hàng'"))
        cloud = CREATE.split("class CloudDataScreen", 1)[1]
        for source in (cloud, legacy):
            self.assertLess(source.index("BookkeepingScreen(initialKind: 'purchase')"), source.rindex("BookkeepingScreen(initialKind: 'sale')"))
            self.assertLess(source.index("OrderManagementScreen(initialKind: 'purchase')"), source.index("OrderManagementScreen(initialKind: 'sale')"))

    def test_separate_management_and_all_pending_days(self):
        manage = (ROOT / "lib/order_management_screen.dart").read_text()
        self.assertIn("late final String kind", manage)
        self.assertIn("return const SalesDeliveryScreen();", manage)
        self.assertNotIn("SegmentedButton", manage)
        self.assertNotIn("onPurchase", DELIVERY)
        self.assertIn("String status = 'all';", manage)
        self.assertIn("String dateMode = 'all';", manage)
        self.assertIn("if (dateMode == 'all') return true;", manage)

    def test_purchase_posts_atomically_on_create(self):
        create = API.split("static Future<Map<String, dynamic>> createOrder", 1)[1].split("static List<Map<String,dynamic>> _purchaseCostRows", 1)[0]
        purchase = create.split("if (immediatePurchase) {", 1)[1]
        self.assertIn("payload['receiptMode'] == 'immediate'", create)
        self.assertIn("'receiptMode':'immediate'", CREATE)
        self.assertIn("tx.set(postedRef", purchase)
        self.assertIn("tx.set(balRef", purchase)
        self.assertIn("tx.set(scopedDoc('stock', pid)", purchase)
        self.assertIn("'status':'confirmed'", purchase)
        self.assertIn("return {'id':id,'status':'pending'}", create)

    def test_purchase_edit_protects_stock_payment_return_and_audit(self):
        edit = API.split("static void _checkPurchaseEdit",1)[1].split("static Future<Map<String, dynamic>> createExpense",1)[0]
        self.assertIn("e.value['version'] != versions[e.key]", edit)
        self.assertIn("doc['dueVnd'] != originalDue", edit)
        self.assertIn("returned.values.any", edit)
        self.assertIn("_checkPurchaseEdit(o,d,stocks);",edit)
        self.assertIn("FamilyServer.runTransaction<void>",edit)
        self.assertIn("beforeOrder",edit)
        self.assertIn("beforeDocument",edit)
        self.assertIn("requestKey",edit)
        self.assertIn("currentQty-old['qty']!",edit)
        self.assertIn("oldBal-oldDue",edit)

    def test_purchase_management_edit_and_return(self):
        manage = (ROOT / "lib/order_management_screen.dart").read_text()
        self.assertIn("PurchaseEditScreen(orderId:doc.id)",manage)
        self.assertIn("LedgerScreen(focusDocumentId:",manage)
        self.assertIn("Phiếu cũ chưa ghi",manage)
        self.assertIn("Ghi sổ phiếu cũ",manage)

    def test_aggregate_stock_at_both_transaction_boundaries(self):
        create=API.split("static Future<Map<String, dynamic>> createOrder",1)[1].split("static List<Map<String,dynamic>> _purchaseCostRows",1)[0]
        confirm=API.split("static Future<Map<String, dynamic>> confirmOrder",1)[1]
        self.assertIn("saleDemandByProduct(lines)",create)
        self.assertLess(create.index("await _reserve(tx"),create.index("tx.set(partyRef"))
        self.assertIn("requireSaleStock(demand",confirm)
        self.assertIn("saleDemandByProduct(draftRows)",CREATE)
        self.assertIn("_draftError() != null ? null : save",CREATE)
        self.assertIn("errorText:_saleStockError",CREATE)
        stock=(ROOT/"lib/sale_stock.dart").read_text()
        self.assertIn("result[id]??0,base",stock)
        self.assertIn("orderBaseMilli",stock)

    def test_contact_picker_and_rejected_queue_recovery(self):
        contact=(ROOT/"lib/phone_contacts_screen.dart").read_text()
        cloud=(ROOT/"lib/cloud_sync.dart").read_text()
        html=(ROOT/"web/index.html").read_text()
        self.assertIn("familyapp-contacts.js",html)
        self.assertIn("parseContactVcards", contact)
        self.assertIn("contactsSharePhone",CREATE)
        self.assertIn("discardStockRejectedOperation",cloud)
        recovery=cloud.split("Future<void> discardStockRejectedOperation",1)[1].split("Future<void> discardSettlementRejectedOperation",1)[0]
        self.assertIn("SALE_STOCK_LIMIT:", recovery)
        self.assertLess(recovery.index("Source.server"),recovery.index("completeOperation"))

    def test_edit_pending_sale_preserves_accounting(self):
        edit=API.split("static Future<void> editSale",1)[1].split("static void _checkSaleActionRevision",1)[0]
        self.assertIn("order['status']!='pending'",edit)
        self.assertIn("!=expectedRevision",edit)
        self.assertIn("tx.get(posted)",edit)
        self.assertIn("saleDemandByProduct(lines)",edit)
        self.assertLess(edit.index("requireSaleStock"),edit.index("tx.update(ref"))
        self.assertIn("'beforeOrder':order",edit)
        self.assertNotIn("tx.set(root.collection('stock')",edit)
        self.assertNotIn("collection('balances')",edit)
        self.assertIn("FamilyApi.editSale",CREATE)
        self.assertIn("if(editing)",CREATE)
        self.assertIn("FamilyApi.saleForEdit",DELIVERY)
        self.assertIn("enabled&&!orderCached?()=>_edit(row):null",DELIVERY)

    def test_stale_action_revision_recovery(self):
        cloud=(ROOT/"lib/cloud_sync.dart").read_text()
        pending=(ROOT/"lib/pending_sync_screen.dart").read_text()
        self.assertIn("_checkSaleActionRevision(o,expectedRevision)",API)
        self.assertIn("_checkSaleActionRevision(s.data()!,expectedRevision)",API)
        self.assertIn("expectedRevision:(row.data['revision']",DELIVERY)
        self.assertIn("SALE_REVISION_CONFLICT:",API)
        self.assertIn("discardSaleRevisionConflict",cloud)
        self.assertIn("discardSaleRevisionConflict",pending)
        self.assertIn("Source.server",cloud.split("Future<void> discardSaleRevisionConflict",1)[1].split("Future<void> discardStockRejectedOperation",1)[0])

    def test_existing_status_contract(self):
        self.assertIn("'status': 'pending'", API)
        self.assertIn("'status': 'confirmed'", API)
        self.assertIn("if (o['status'] == 'confirmed')", API)
        self.assertIn("bool get delivered => status == 'confirmed'", REPORT)
        self.assertIn("bool get pending => status == 'pending'", REPORT)

    def test_quick_product_only_in_purchase_and_no_stock_post(self):
        self.assertIn("onCreate: kind=='purchase'?_createPurchaseProduct:null",CREATE)
        self.assertIn("kind=='sale' && selectableDocs.isEmpty",CREATE)
        self.assertIn("if (docs.isEmpty && kind != 'purchase')",CREATE)
        self.assertIn("QuickProductDialog(initialName:query",CREATE)
        self.assertIn("Navigator.pop(context,_MasterRecord(result.id,result.data))",CREATE)
        quick=API.split('static Future<QuickProductResult> createProductForPurchase',1)[1].split('/// Create a supplier only',1)[0]
        self.assertIn("FamilyServer.runTransaction<QuickProductResult>",quick)
        self.assertIn("Source.server",quick)
        self.assertIn("created:false",quick)
        self.assertNotIn("collection('stock')",quick)
        self.assertNotIn("collection('balances')",quick)
        self.assertIn("tx.set(target",quick)

if __name__ == "__main__":
    unittest.main(verbosity=2)
