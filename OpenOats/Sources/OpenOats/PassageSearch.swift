import Foundation
import SQLite3

/// One private FTS index, immutable after construction, per loaded meeting library.
final class PassageSearch: @unchecked Sendable {
    private let db: OpaquePointer
    private let releaseText = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(_ documents: [(title:String, people:String, lines:[String])]) throws {
        var connection: OpaquePointer?
        guard sqlite3_open(":memory:", &connection) == SQLITE_OK, let connection else { throw WorkspaceError("Could not open the search index.") }
        db = connection
        guard sqlite3_exec(connection,"CREATE VIRTUAL TABLE notes USING fts5(meeting UNINDEXED,title,people,passage,tokenize='porter unicode61'); BEGIN",nil,nil,nil) == SQLITE_OK else { throw WorkspaceError("Meeting search is unavailable.") }
        var insert: OpaquePointer?
        guard sqlite3_prepare_v2(connection,"INSERT INTO notes VALUES(?,?,?,?)",-1,&insert,nil) == SQLITE_OK else { throw WorkspaceError("Could not build the search index.") }
        defer { sqlite3_finalize(insert) }
        for (index,doc) in documents.enumerated() {
            sqlite3_bind_int64(insert,1,Int64(index))
            sqlite3_bind_text(insert,2,doc.title,-1,releaseText)
            sqlite3_bind_text(insert,3,doc.people,-1,releaseText)
            for line in doc.lines where !line.hasPrefix("#") && line.count > 8 {
                sqlite3_bind_text(insert,4,line,-1,releaseText)
                guard sqlite3_step(insert) == SQLITE_DONE else { throw WorkspaceError("Could not index a meeting.") }
                sqlite3_reset(insert)
            }
        }
        sqlite3_exec(connection,"COMMIT",nil,nil,nil)
    }
    deinit { sqlite3_close(db) }

    func find(_ question:String) -> [(Int,String)] {
        let stop = Set("a an and any are as at about be by can could did do does for from give had has have how i in is it me meeting meetings my of on or our please said say tell that the their there these they this to us was we were what when where which who with would you".components(separatedBy:" "))
        let terms = Set(question.lowercased().components(separatedBy:CharacterSet.alphanumerics.inverted).filter { $0.count > 1 && !stop.contains($0) })
        guard !terms.isEmpty else { return [] }
        var stmt: OpaquePointer?
        let sql = "SELECT meeting,snippet(notes,3,'','','…',48) FROM notes WHERE notes MATCH ? ORDER BY bm25(notes,0,2,1,4) LIMIT 80"
        guard sqlite3_prepare_v2(db,sql,-1,&stmt,nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        var hits:[(Int,String)] = []
        let parts = terms.sorted().map { "\"" + $0 + "\"" }
        for join in [" AND "," OR "] {
            sqlite3_bind_text(stmt,1,parts.joined(separator:join),-1,releaseText)
            while sqlite3_step(stmt) == SQLITE_ROW && hits.count < 6 {
                let meeting = Int(sqlite3_column_int64(stmt,0))
                let passage = String(cString:sqlite3_column_text(stmt,1))
                if hits.filter({$0.0 == meeting}).count < 3 && !hits.contains(where:{$0.1 == passage}) {
                    hits.append((meeting,String(passage.prefix(650))))
                }
            }
            if !hits.isEmpty { break }
            sqlite3_reset(stmt)
        }
        return hits
    }
}
