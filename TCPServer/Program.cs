using Microsoft.EntityFrameworkCore;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;

// ==================== ENTITY MODELS ====================
public class Ticker
{
    public int Id { get; set; }
    public string Symbol { get; set; } = string.Empty;
    public List<Price> Prices { get; set; } = new();
}

public class Price
{
    public int Id { get; set; }
    public int TickerId { get; set; }
    public double PriceValue { get; set; }
    public DateTime Date { get; set; }
    public Ticker Ticker { get; set; } = null!;
}

// ==================== DATABASE CONTEXT ====================
public class StockDbContext : DbContext
{
    public DbSet<Ticker> Tickers { get; set; } = null!;
    public DbSet<Price> Prices { get; set; } = null!;

    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder)
    {
        var connectionString = Environment.GetEnvironmentVariable("DB_CONNECTION_STRING") 
            ?? "Server=localhost,1433;Database=StockDB;User Id=sa;Password=XXX777XXX32!;TrustServerCertificate=True;";
        
        optionsBuilder.UseSqlServer(connectionString);
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        // Configure relationships
        modelBuilder.Entity<Price>()
            .HasOne(p => p.Ticker)
            .WithMany(t => t.Prices)
            .HasForeignKey(p => p.TickerId);
    }
}

// ==================== TCP SERVER ====================
class ServerProgram
{
    static void Main()
    {
        Console.WriteLine("=== TCP Stock Price Server ===");
        Console.WriteLine("Initializing database...");

        // Initialize and seed database
        using (var db = new StockDbContext())
        {
            try
            {
                db.Database.EnsureCreated();
                
                // Seed sample data if empty
                if (!db.Tickers.Any())
                {
                    Console.WriteLine("Seeding sample data...");
                    
                    var appl = new Ticker { Symbol = "AAPL" };
                    var googl = new Ticker { Symbol = "GOOGL" };
                    var msft = new Ticker { Symbol = "MSFT" };
                    
                    db.Tickers.AddRange(appl, googl, msft);
                    db.SaveChanges();
                    
                    db.Prices.AddRange(
                        new Price { TickerId = appl.Id, PriceValue = 178.50, Date = DateTime.Now.AddDays(-2) },
                        new Price { TickerId = appl.Id, PriceValue = 180.25, Date = DateTime.Now.AddDays(-1) },
                        new Price { TickerId = appl.Id, PriceValue = 182.75, Date = DateTime.Now },
                        
                        new Price { TickerId = googl.Id, PriceValue = 142.30, Date = DateTime.Now.AddDays(-2) },
                        new Price { TickerId = googl.Id, PriceValue = 143.15, Date = DateTime.Now.AddDays(-1) },
                        new Price { TickerId = googl.Id, PriceValue = 144.80, Date = DateTime.Now },
                        
                        new Price { TickerId = msft.Id, PriceValue = 378.90, Date = DateTime.Now.AddDays(-2) },
                        new Price { TickerId = msft.Id, PriceValue = 380.45, Date = DateTime.Now.AddDays(-1) },
                        new Price { TickerId = msft.Id, PriceValue = 382.20, Date = DateTime.Now }
                    );
                    db.SaveChanges();
                    
                    Console.WriteLine("✓ Sample data seeded successfully");
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine($"⚠️  Database initialization warning: {ex.Message}");
                Console.WriteLine("Server will start but may fail on client connections.");
            }
        }

        // Start TCP Server
        var port = int.Parse(Environment.GetEnvironmentVariable("TCP_PORT") ?? "5000");
        TcpListener server = new TcpListener(IPAddress.Any, port);
        
        try
        {
            server.Start();
            Console.WriteLine($"✓ TCP Server started on port {port}");
            Console.WriteLine("Waiting for client connections...");
            Console.WriteLine("Available tickers: AAPL, GOOGL, MSFT");
            Console.WriteLine("");

            while (true)
            {
                var client = server.AcceptTcpClient();
                Console.WriteLine($"[{DateTime.Now:HH:mm:ss}] Client connected from {client.Client.RemoteEndPoint}");
                
                Task.Run(() => HandleClient(client));
            }
        }
        catch (Exception ex)
        {
            Console.WriteLine($"❌ Server error: {ex.Message}");
        }
        finally
        {
            server.Stop();
        }
    }

    static void HandleClient(TcpClient client)
    {
        try
        {
            using var stream = client.GetStream();
            byte[] buffer = new byte[1024];
            int bytesRead = stream.Read(buffer, 0, buffer.Length);
            string ticker = Encoding.UTF8.GetString(buffer, 0, bytesRead).Trim().ToUpper();

            Console.WriteLine($"[{DateTime.Now:HH:mm:ss}] Request for ticker: {ticker}");

            using var db = new StockDbContext();
            
            var price = db.Prices
                .Where(p => p.Ticker.Symbol == ticker)
                .OrderByDescending(p => p.Date)
                .Select(p => new { p.PriceValue, p.Date })
                .FirstOrDefault();

            string response;
            if (price != null)
            {
                response = $"{ticker}: ${price.PriceValue:F2} (as of {price.Date:yyyy-MM-dd HH:mm})";
                Console.WriteLine($"[{DateTime.Now:HH:mm:ss}] ✓ Found: {response}");
            }
            else
            {
                response = $"Ticker '{ticker}' not found in database";
                Console.WriteLine($"[{DateTime.Now:HH:mm:ss}] ⚠️  Ticker not found: {ticker}");
            }

            byte[] data = Encoding.UTF8.GetBytes(response);
            stream.Write(data, 0, data.Length);
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[{DateTime.Now:HH:mm:ss}] ❌ Error handling client: {ex.Message}");
        }
        finally
        {
            client.Close();
            Console.WriteLine($"[{DateTime.Now:HH:mm:ss}] Client disconnected");
        }
    }
}
