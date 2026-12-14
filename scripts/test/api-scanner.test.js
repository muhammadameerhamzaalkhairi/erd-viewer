// The backend scanner, on small made-up C# samples.
import assert from 'node:assert/strict'
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import test from 'node:test'
import { countHttpAttributes } from '../api-scanner/report.js'
import { scan } from '../api-scanner/scan.js'
import { ConfigError, matcher, readConfig } from '../api-scanner/sources.js'
import { parseSql } from '../parser/parse.js'

const schema = parseSql(`
CREATE TABLE dbo.AUTHOR (author_id int IDENTITY PRIMARY KEY, full_name nvarchar(50) NOT NULL);
CREATE TABLE dbo.BOOK (book_id int IDENTITY PRIMARY KEY, author_id int NOT NULL REFERENCES dbo.AUTHOR, title nvarchar(100), price int, sold_at datetime2 NULL);
CREATE TABLE dbo.AUDIT (audit_id int PRIMARY KEY, note nvarchar(50));
GO
CREATE PROCEDURE dbo.usp_ArchiveBook @BookId int AS
BEGIN
  INSERT INTO dbo.AUDIT (audit_id, note) SELECT book_id, title FROM dbo.BOOK WHERE book_id = @BookId;
END
GO
`)

const sample = {
  'Program.cs': `
    var builder = WebApplication.CreateBuilder(args);
    builder.Services.AddDbContext<ShopContext>();
    builder.Services.AddScoped<IBookService, BookService>();
    var app = builder.Build();
    app.MapControllers();
    app.MapGet("/health", () => Results.Ok()).AllowAnonymous();
  `,
  'Controllers/BooksController.cs': `
    namespace Shop;
    public static class Roles { public const string Admin = "ADMIN"; public const string Clerk = "CLERK"; }

    [ApiController]
    [Route("api/[controller]")]
    [Authorize(Roles = Roles.Admin + "," + Roles.Clerk)]
    public class BooksController : ControllerBase
    {
        private readonly IBookService _books;
        public BooksController(IBookService books) { _books = books; }

        // [HttpGet("commented-out")]
        [HttpGet]
        public async Task<IActionResult> List([FromQuery] string search, CancellationToken token) => Ok(await _books.ListAsync(search));

        [HttpPost("{id:int}/archive")]
        [AllowAnonymous]
        public async Task<IActionResult> Archive(int id, [FromBody] ArchiveRequest request) { await _books.ArchiveAsync(id); return NoContent(); }

        [HttpDelete("{id:int}")]
        public async Task<IActionResult> Remove(int id) { await _books.RemoveAsync(id); return NoContent(); }

        [HttpGet("~/api/titles")]
        public async Task<IActionResult> Titles() { return Ok(await _books.TitlesAsync()); }
    }
  `,
  'Services/BookService.cs': `
    public interface IBookService { }
    public class BookService : IBookService
    {
        private readonly ShopContext _db;
        public BookService(ShopContext db) => _db = db;

        public async Task<List<Book>> ListAsync(string search)
        {
            return await _db.Books.AsNoTracking()
                .Include(b => b.Author)
                .Where(b => b.SoldAt == null && b.Title.Contains(search))
                .OrderByDescending(b => b.Price)
                .Take(10)
                .ToListAsync();
        }

        public Task ArchiveAsync(int id) => RunAsync("dbo.usp_ArchiveBook", id);

        private async Task RunAsync(string procedure, int id)
        {
            using var command = _db.Database.GetDbConnection().CreateCommand();
            command.CommandText = procedure;
            command.CommandType = CommandType.StoredProcedure;
            await command.ExecuteNonQueryAsync();
        }

        public async Task RemoveAsync(int id)
        {
            var book = await _db.Books.FirstAsync(b => b.BookId == id);
            book.Price += 1;
            _db.Books.Remove(book);
            _db.Authors.Add(new Author { FullName = "x" });
            await _db.SaveChangesAsync();
            await _db.Database.ExecuteSqlInterpolatedAsync($"UPDATE dbo.AUDIT SET note = N'gone' WHERE audit_id = {id}");
        }

        public async Task<List<string>> TitlesAsync()
        {
            return await (from b in _db.Books
                          join a in _db.Authors on b.AuthorId equals a.AuthorId
                          where a.FullName != ""
                          orderby b.Title
                          select b.Title).ToListAsync();
        }
    }
  `,
  'Data/ShopContext.cs': `
    public class ShopContext : DbContext
    {
        public DbSet<Book> Books { get; set; }
        public DbSet<Author> Authors { get; set; }

        protected override void OnModelCreating(ModelBuilder modelBuilder)
        {
            modelBuilder.Entity<Book>(entity =>
            {
                entity.ToTable("BOOK");
                entity.HasKey(e => e.BookId);
                entity.Property(e => e.BookId).HasColumnName("book_id");
                entity.Property(e => e.AuthorId).HasColumnName("author_id");
                entity.HasOne(d => d.Author).WithMany(p => p.Books).HasForeignKey(d => d.AuthorId);
            });
            modelBuilder.Entity<Author>(entity => { entity.HasKey(e => e.AuthorId); });
        }
    }
  `,
  'Models/Book.cs': `
    public class Book { public int BookId { get; set; } public int AuthorId { get; set; } public string Title { get; set; } = ""; public int Price { get; set; } public DateTime? SoldAt { get; set; } public virtual Author Author { get; set; } = null!; }
    public class Author { public int AuthorId { get; set; } public string FullName { get; set; } = ""; public virtual ICollection<Book> Books { get; set; } = new List<Book>(); }
  `,
}

const sources = Object.entries(sample).map(([path, text]) => ({ path, text }))
const api = scan(sources, schema)
const endpoint = (id) => api.endpoints.find((e) => e.id === id)
const queriesOf = (method) => api.methods[method].queries

test('controller routes, verbs, parameters and authorisation', () => {
  assert.deepEqual(api.endpoints.map((e) => e.id).sort(), [
    'DELETE /api/Books/{id:int}', 'GET /api/Books', 'GET /api/titles', 'GET /health', 'POST /api/Books/{id:int}/archive',
  ])
  const list = endpoint('GET /api/Books')
  assert.deepEqual(list.parameters, [{ name: 'search', type: 'string', source: 'query' }])
  assert.deepEqual(list.auth.roles, ['ADMIN', 'CLERK'])
  const archive = endpoint('POST /api/Books/{id:int}/archive')
  assert.deepEqual(archive.parameters.map((p) => p.source), ['route', 'body'])
  assert.equal(archive.auth.anonymous, true)
  assert.equal(archive.auth.required, false)
  assert.equal(countHttpAttributes(sources), 4)
})

test('an injected interface resolves to its registered class', () => {
  const [hop] = endpoint('GET /api/Books').chain.children
  assert.equal(hop.method, 'BookService.ListAsync')
  assert.equal(api.methods[hop.method].layer, 'service')
  assert.equal(api.methods[hop.method].file, 'Services/BookService.cs')
})

test('a LINQ chain with Where, Include, OrderBy and Take becomes approximate SQL', () => {
  const [query] = queriesOf('BookService.ListAsync')
  assert.equal(query.kind, 'linq')
  assert.equal(query.confidence, 'approximate')
  assert.match(query.sql, /^SELECT TOP 10 b\.\*, a\.\*/)
  assert.match(query.sql, /FROM dbo\.BOOK AS b\nLEFT JOIN dbo\.AUTHOR AS a ON a\.author_id = b\.author_id/)
  assert.match(query.sql, /WHERE b\.sold_at IS NULL AND b\.title LIKE N'%' \+ @search \+ N'%'/)
  assert.match(query.sql, /ORDER BY b\.price DESC$/)
  assert.deepEqual(query.reads.sort(), ['dbo.AUTHOR', 'dbo.BOOK'])
  assert.match(query.originalCode, /\.Take\(10\)/)
})

test('a procedure name passed to a helper is followed, with its tables', () => {
  const id = 'BookService.RunAsync(dbo.usp_ArchiveBook)'
  const [query] = queriesOf(id)
  assert.equal(query.kind, 'storedProcedure')
  assert.equal(query.confidence, 'exact')
  assert.equal(query.sql, 'EXEC dbo.usp_ArchiveBook @BookId')
  assert.deepEqual(query.writes, ['dbo.AUDIT'])
  const archive = endpoint('POST /api/Books/{id:int}/archive')
  assert.deepEqual(archive.procedures, ['dbo.usp_ArchiveBook'])
  assert.deepEqual(archive.viaProcedures, { read: ['dbo.BOOK'], write: ['dbo.AUDIT'] })
  assert.deepEqual(api.usage.procedures['dbo.usp_ArchiveBook'], [archive.id])
})

test('raw SQL, inserts, deletes and tracked updates', () => {
  const queries = queriesOf('BookService.RemoveAsync')
  const sql = queries.map((q) => q.sql).join('\n---\n')
  assert.match(sql, /DELETE FROM dbo\.BOOK\nWHERE book_id = @book_BookId/)
  assert.match(sql, /INSERT INTO dbo\.AUTHOR \(FullName\)|INSERT INTO dbo\.AUTHOR \(full_name\)/)
  assert.match(sql, /UPDATE dbo\.BOOK\nSET price = price \+ 1/)
  const raw = queries.find((q) => q.kind === 'rawSql')
  assert.equal(raw.confidence, 'exact')
  assert.match(raw.sql, /WHERE audit_id = @id/)
  assert.deepEqual(raw.writes, ['dbo.AUDIT'])
})

test('query syntax is one joined query', () => {
  const queries = queriesOf('BookService.TitlesAsync')
  assert.equal(queries.length, 1)
  assert.match(queries[0].sql, /JOIN dbo\.AUTHOR AS a ON b\.author_id = a\./)
  assert.match(queries[0].sql, /ORDER BY b\./)
})

test('a missing or wrong backend path is reported clearly', () => {
  const folder = mkdtempSync(join(tmpdir(), 'erd-config-'))
  try {
    assert.throws(() => readConfig(folder), ConfigError)
    writeFileSync(join(folder, 'erd.config.json'), JSON.stringify({ backendPath: 'no/such/folder' }))
    assert.throws(() => readConfig(folder), /not a folder/)
  } finally {
    rmSync(folder, { recursive: true })
  }
  assert.ok(matcher('bin')('src/bin/x.cs'))
  assert.ok(!matcher('bin')('binder/x.cs'))
  assert.ok(matcher('**/*.g.cs')('a/b/c.g.cs'))
})
