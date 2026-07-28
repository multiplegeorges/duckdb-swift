//
//  DuckDB
//  https://github.com/duckdb/duckdb-swift
//
//  Copyright © 2018-2024 Stichting DuckDB Foundation
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
//  FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
//  IN THE SOFTWARE.

#if compiler(>=6.0)
internal import Cduckdb
#else
@_implementationOnly import Cduckdb
#endif

/// An object representing a connection to a DuckDB database
///
/// A connection through which a database can be queried
///
/// For each database, you can create one or many connections using
/// ``Database/connect()``.
/// As individual connections are locked during querying it is recommended that
/// in contexts where blocking is undesirable, connections should be accessed
/// asynchronously through an actor or via a background queue.
///
/// The following example creates a new in-memory database and connects to it.
///
/// ```swift
/// do {
///   let database = try Database(store: .inMemory)
///   let connection = try database.connect()
/// }
/// catch {
///   // handle error
/// }
/// ```
public final class Connection: Sendable {

  private let database: Database
  private let ptr = UnsafeMutablePointer<duckdb_connection?>.allocate(capacity: 1)

  /// Creates a new connection
  ///
  /// Instantiates a connection through which a database can be queried
  ///
  /// - Parameter database: the database to connect to
  /// - Throws: ``DatabaseError/connectionFailedToInitialize`` if the connection
  ///   failed to instantiate
  public init(database: Database) throws {
    self.database = database
    let status = database.withCDatabase { duckdb_connect($0, ptr) }
    guard status == .success else { throw DatabaseError.connectionFailedToInitialize }
  }

  deinit {
    duckdb_disconnect(ptr)
    ptr.deallocate()
  }
  
  /// Perform a database query
  ///
  /// Takes a raw SQL statement and passes it to the database engine for
  /// execution, returning the result.
  ///
  /// - Note: This is a blocking operation
  /// - Parameter sql: the query string as SQL
  /// - Throws: ``DatabaseError/connectionQueryError(reason:)`` if the query
  ///   did not execute successfully
  /// - Returns: a query result set
  public func query(_ sql: String) throws -> ResultSet {
    try ResultSet(connection: self, sql: sql)
  }
  
  /// Execute a database query
  ///
  /// Takes a raw SQL statement and passes it to the database engine for
  /// execution, ignoring the result.
  ///
  /// - Note: This is a blocking operation
  /// - Parameter sql: the query string as SQL
  /// - Throws: ``DatabaseError/connectionQueryError(reason:)`` if the query
  ///   did not execute successfully
  public func execute(_ sql: String) throws {
    let status = sql.withCString { queryStrPtr in
      duckdb_query(ptr.pointee, queryStrPtr, nil)
    }
    guard status == .success else {
      throw DatabaseError.connectionQueryError(reason: nil)
    }
  }
  
  /// How far the statement currently running on this connection has got.
  ///
  /// Mirrors `duckdb_query_progress`. `percentage` is negative when DuckDB
  /// cannot estimate — nothing running, or a plan whose cardinality it cannot
  /// predict — so callers must treat it as "unknown", not as zero.
  ///
  /// Requires `SET enable_progress_bar = true` on the connection; DuckDB does
  /// not track progress otherwise. Consider also `SET enable_progress_bar_print
  /// = false` (it prints to stdout by default) and `SET progress_bar_time = 0`
  /// (it otherwise waits 2 s before tracking).
  public struct Progress: Sendable, Equatable {
    /// 0...100, or negative when DuckDB has no estimate.
    public let percentage: Double
    public let rowsProcessed: UInt64
    public let totalRowsToProcess: UInt64

    /// Whether `percentage` means anything.
    public var isKnown: Bool { percentage >= 0 }
  }

  /// A snapshot of the running statement's progress. Safe to call from a
  /// DIFFERENT thread than the one blocked in `query`/`execute` — which is the
  /// only way it is useful, and the same reason `interrupt()` exists.
  ///
  /// Added for Loupe alongside `interrupt()`: upstream 1.1.3 surfaces neither,
  /// and `duckdb_query_progress` is unreachable from outside this module for
  /// the same reasons (`Cduckdb` is `@_implementationOnly`, `ptr` is private,
  /// `Cduckdb` is not a package product). No Cduckdb type appears in this
  /// signature.
  public func queryProgress() -> Progress {
    let raw = duckdb_query_progress(ptr.pointee)
    return Progress(percentage: raw.percentage,
                    rowsProcessed: raw.rows_processed,
                    totalRowsToProcess: raw.total_rows_to_process)
  }

  /// Asks DuckDB to abort whatever this connection is currently executing.
  ///
  /// Sets the client context's interrupt flag. `PipelineExecutor` checks it once
  /// per chunk, in the operator loop, and at every `StartOperator`, and throws
  /// `InterruptException` — so an in-flight statement fails fast instead of
  /// running to completion. The interrupted `query`/`execute` call throws
  /// ``DatabaseError/connectionQueryError(reason:)`` with DuckDB's own
  /// "INTERRUPT" message.
  ///
  /// Intended to be called from a DIFFERENT thread than the one blocked in
  /// `query`/`execute`; that is the only way it can be useful, and it is what
  /// the underlying flag is designed for. A no-op when nothing is running, and
  /// safe after the statement has already finished.
  ///
  /// Added for Loupe (github.com/multiplegeorges/duckdb-swift, branch
  /// `loupe-interrupt-1.1.3`): upstream 1.1.3 surfaces no cancellation, and
  /// `duckdb_interrupt` is unreachable from outside this module because
  /// `Cduckdb` is imported `@_implementationOnly`, `ptr` is private, and
  /// `Cduckdb` is not a package product. No Cduckdb type appears in this
  /// signature, so the implementation-only import is not violated.
  public func interrupt() {
    duckdb_interrupt(ptr.pointee)
  }

  func withCConnection<T>(_ body: (duckdb_connection?) throws -> T) rethrows -> T {
    try body(ptr.pointee)
  }
}
