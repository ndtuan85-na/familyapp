"""Run real SQLite SQL extracted from the Dart Store schema, no Firebase.
This verifies the persisted schema/SQL semantics, not the Dart web worker.
"""
import pathlib, sqlite3, re, json, tempfile, unittest
SOURCE = (pathlib.Path(__file__).resolve().parents[1] / 'lib/store.dart').read_text()
SCHEMA = re.findall(r"db\.execute\(\s*(?:'''(.*?)'''|'([^']*)')\s*\)", SOURCE, re.S)
class StoreSQL(unittest.TestCase):
    def test_schema_retry_owner_and_reopen(self):
        self.assertGreaterEqual(len(SCHEMA), 7)
        with tempfile.TemporaryDirectory() as tmp:
            filename = str(pathlib.Path(tmp) / 'fake.db')
            with sqlite3.connect(filename) as conn:
                for multi, single in SCHEMA: conn.execute(multi or single)
                payload = json.dumps({'kind': 'purchase','paidVnd': 400000})
                sql = "INSERT OR IGNORE INTO pending_operations(id,uid,household_id,op_type,payload,created_at) VALUES(?,?,?,?,?,?)"
                conn.execute(sql, ('id','u','h','createOrder',payload,'2026-01-01'))
                conn.execute(sql, ('id','u','h','createOrder','{}','2026-01-02'))
                conn.execute("UPDATE pending_operations SET attempts=attempts+1, last_error=? WHERE id=?", ('offline','id'))
                self.assertEqual(conn.execute("SELECT count(*) FROM pending_operations WHERE uid=? AND household_id=?", ('other','h')).fetchone()[0], 0)
            with sqlite3.connect(filename) as conn:
                self.assertEqual(conn.execute("SELECT payload,attempts,last_error FROM pending_operations WHERE id=?", ('id',)).fetchone(), (payload,1,'offline'))
                conn.execute("DELETE FROM pending_operations WHERE id=?", ('id',))
                self.assertEqual(conn.execute("SELECT count(*) FROM pending_operations").fetchone()[0],0)
    def test_cache_and_legacy_schema(self):
        with sqlite3.connect(':memory:') as conn:
            for multi, single in SCHEMA: conn.execute(multi or single)
            conn.execute("INSERT INTO entries VALUES(?,?,?,?)", ('legacy','purchase','2026-01-01','{}'))
            conn.execute("INSERT INTO outbox VALUES(?,?)", ('legacy','2026-01-01'))
            self.assertEqual(conn.execute("SELECT e.* FROM entries e INNER JOIN outbox o ON e.id=o.id ORDER BY o.queued_at").fetchone()[0], 'legacy')
            conn.execute("INSERT INTO cached_master VALUES(?,?,?,?)", ('h','products','p','{}'))
            conn.execute("INSERT INTO cached_master VALUES(?,?,?,?)", ('h2','products','p','{}'))
            conn.execute("DELETE FROM cached_master WHERE household_id=? AND collection_name=?", ('h','products'))
            self.assertEqual(conn.execute("SELECT household_id FROM cached_master").fetchone()[0], 'h2')
if __name__ == '__main__': unittest.main(verbosity=2)
