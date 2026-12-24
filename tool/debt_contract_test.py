"""Static integration contracts; not a substitute for Flutter/emulator execution."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
def read(name):return (ROOT/name).read_text()
class DebtContract(unittest.TestCase):
    def test_only_posted_and_original_amounts_not_remaining_due(self):
        calc=read('lib/debt_statement.dart')
        self.assertIn("row['status']!='posted'",calc)
        self.assertIn("total,paid,paid",calc)
        self.assertIn("dueReductionVnd",calc)
        self.assertNotIn("row['dueVnd']",calc)
        self.assertIn("opening+increase-paid-returnReduction",calc)
    def test_partner_flow(self):
        ui=read('lib/balance_screen.dart')
        for token in ('PartyDebtScreen','Còn nợ','Tìm tên hoặc số điện thoại','Thanh toán hết nợ','Nợ đầu kỳ','Nợ cuối kỳ theo sổ','debtStatementCsv','Chọn kỳ'):
            self.assertIn(token,ui)
        self.assertIn("where('counterpartyId',isEqualTo:widget.partyId)",ui)
        self.assertIn('statement.ledgerTotal!=current',ui)
        self.assertIn('parseOrderAmount(amount.text',ui)
        self.assertIn('final id=const Uuid().v4()',ui)
        self.assertIn('hasPendingOperation(id)',ui)
        ledger=read('lib/ledger_screen.dart')
        self.assertIn('PartyDebtScreen',ledger)
        self.assertNotIn("queueAndSync(\n          'settlement'",ledger)
    def test_receipt_transaction_validations(self):
        api=read('lib/v2_api.dart')
        settle=api.split('static Future<Map<String, dynamic>> recordSettlement',1)[1].split('static Future<Map<String, dynamic>> operationStatus',1)[0]
        self.assertLess(settle.index('if(prior.exists)'),settle.index('final allocations'))
        self.assertIn('return cmp==0?a.id.compareTo(b.id):cmp',settle)
        self.assertIn('SETTLEMENT_LIMIT:',settle)
        posting=api.split("if (kind == 'collect' || kind == 'paySupplier') {",1)[1].split('final lines = _normalizeLines',1)[0]
        self.assertLess(posting.index('if (current < paid)'),posting.index('tx.update(ref'))
        self.assertLess(posting.index('if (n > due)'),posting.index('tx.update(ref'))
        self.assertIn('_validateSettlementRetry',posting)
        self.assertIn("'previousBalanceVnd':before",posting)
        self.assertIn("'remainingBalanceVnd': current",posting)
    def test_rejected_payment_never_silently_retried_or_deleted(self):
        sync=read('lib/cloud_sync.dart')
        self.assertIn("contains('SETTLEMENT_LIMIT:')&&!retryRejectedSettlement",sync)
        method=sync.split('Future<void> discardSettlementRejectedOperation',1)[1].split('Future<int> sync',1)[0]
        self.assertLess(method.index('Source.server'),method.index('completeOperation'))
        self.assertIn('if(snap.exists)throw',method)
        self.assertIn('retryRejectedSettlement:true',read('lib/pending_sync_screen.dart'))
if __name__=='__main__':unittest.main(verbosity=2)
