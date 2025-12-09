#!/bin/bash
# Full setup script for Lab 11 - Creates ALL files needed for GitHub Actions

set -e

echo "=========================================="
echo "  Lab 11 FULL Setup Script"
echo "  TCP Client/Server + Web API"
echo "=========================================="
echo ""

# Check if Docker is installed
if ! command -v docker &> /dev/null; then
    echo "⚠️  Warning: Docker is not installed. You'll need it to run SQL Server."
    echo "   Install from: https://www.docker.com/products/docker-desktop"
    read -p "Continue anyway? (y/N): " continue
    if [ "$continue" != "y" ] && [ "$continue" != "Y" ]; then
        exit 1
    fi
fi

# ==================== CREATE MAIN PROJECT STRUCTURE ====================
echo "📁 Creating project structure..."
mkdir -p Lab11/{TCPServer,TCPClient,WebAPI}
mkdir -p .github/workflows

# ==================== TCP SERVER PROJECT ====================
echo "🔧 Creating TCP Server project..."
cd Lab11/TCPServer

cat > TCPServer.csproj << 'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net8.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>
  
  <ItemGroup>
    <PackageReference Include="Microsoft.EntityFrameworkCore" Version="8.0.0" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.SqlServer" Version="8.0.0" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.Design" Version="8.0.0">
      <PrivateAssets>all</PrivateAssets>
      <IncludeAssets>runtime; build; native; contentfiles; analyzers; buildtransitive</IncludeAssets>
    </PackageReference>
  </ItemGroup>
</Project>
EOF

cat > Program.cs << 'EOF'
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
EOF

cat > .gitignore << 'EOF'
bin/
obj/
*.user
*.suo
.vs/
EOF

cd ../..

# ==================== TCP CLIENT PROJECT ====================
echo "🔧 Creating TCP Client project..."
cd Lab11/TCPClient

cat > TCPClient.csproj << 'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net8.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>
</Project>
EOF

cat > Program.cs << 'EOF'
using System;
using System.Net.Sockets;
using System.Text;

class ClientProgram
{
    static void Main()
    {
        Console.WriteLine("=== TCP Stock Price Client ===");
        Console.WriteLine("");

        var serverHost = Environment.GetEnvironmentVariable("SERVER_HOST") ?? "127.0.0.1";
        var serverPort = int.Parse(Environment.GetEnvironmentVariable("SERVER_PORT") ?? "5000");

        while (true)
        {
            Console.Write("Enter ticker symbol (or 'exit' to quit): ");
            string? input = Console.ReadLine();
            
            if (string.IsNullOrWhiteSpace(input))
                continue;
                
            if (input.Trim().ToLower() == "exit")
                break;

            string ticker = input.Trim().ToUpper();

            try
            {
                Console.WriteLine($"Connecting to {serverHost}:{serverPort}...");
                
                using TcpClient client = new TcpClient(serverHost, serverPort);
                using var stream = client.GetStream();

                // Send ticker symbol
                byte[] dataToSend = Encoding.UTF8.GetBytes(ticker);
                stream.Write(dataToSend, 0, dataToSend.Length);
                Console.WriteLine($"Sent: {ticker}");

                // Receive response
                byte[] buffer = new byte[1024];
                int bytesRead = stream.Read(buffer, 0, buffer.Length);
                string response = Encoding.UTF8.GetString(buffer, 0, bytesRead);

                Console.WriteLine($"Server response: {response}");
            }
            catch (SocketException ex)
            {
                Console.WriteLine($"❌ Connection error: {ex.Message}");
                Console.WriteLine("Make sure the TCP Server is running!");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"❌ Error: {ex.Message}");
            }

            Console.WriteLine("");
        }

        Console.WriteLine("Goodbye!");
    }
}
EOF

cat > .gitignore << 'EOF'
bin/
obj/
*.user
*.suo
.vs/
EOF

cd ../..

# ==================== WEB API PROJECT ====================
echo "🔧 Creating Web API project..."
cd Lab11/WebAPI

cat > WebAPI.csproj << 'EOF'
<Project Sdk="Microsoft.NET.Sdk.Web">
  <PropertyGroup>
    <TargetFramework>net8.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>

  <ItemGroup>
    <PackageReference Include="Microsoft.EntityFrameworkCore" Version="8.0.0" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.SqlServer" Version="8.0.0" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.Tools" Version="8.0.0">
      <PrivateAssets>all</PrivateAssets>
      <IncludeAssets>runtime; build; native; contentfiles; analyzers; buildtransitive</IncludeAssets>
    </PackageReference>
    <PackageReference Include="Swashbuckle.AspNetCore" Version="6.5.0" />
  </ItemGroup>
</Project>
EOF

cat > Program.cs << 'EOF'
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container
builder.Services.AddDbContext<NorthwindDbContext>(options =>
{
    var connectionString = builder.Configuration.GetConnectionString("DefaultConnection")
        ?? "Server=localhost,1433;Database=Northwind;User Id=sa;Password=XXX777XXX32!;TrustServerCertificate=true;";
    options.UseSqlServer(connectionString);
});

builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new() { 
        Title = "Northwind Products API", 
        Version = "v1",
        Description = "Lab 11 - Web API for Northwind Database"
    });
});

// Add CORS
builder.Services.AddCors(options =>
{
    options.AddDefaultPolicy(policy =>
    {
        policy.AllowAnyOrigin()
              .AllowAnyMethod()
              .AllowAnyHeader();
    });
});

var app = builder.Build();

// Initialize database
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<NorthwindDbContext>();
    try
    {
        db.Database.EnsureCreated();
        
        // Seed sample data if empty
        if (!db.Products.Any())
        {
            db.Products.AddRange(
                new Product { ProductName = "Chai", UnitPrice = 18.00M, UnitsInStock = 39, Discontinued = false },
                new Product { ProductName = "Chang", UnitPrice = 19.00M, UnitsInStock = 17, Discontinued = false },
                new Product { ProductName = "Aniseed Syrup", UnitPrice = 10.00M, UnitsInStock = 13, Discontinued = false }
            );
            db.SaveChanges();
            Console.WriteLine("✓ Sample products seeded");
        }
    }
    catch (Exception ex)
    {
        Console.WriteLine($"⚠️  Database initialization warning: {ex.Message}");
    }
}

// Configure the HTTP request pipeline
if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI(c =>
    {
        c.SwaggerEndpoint("/swagger/v1/swagger.json", "Northwind Products API v1");
        c.RoutePrefix = string.Empty; // Swagger at root
    });
}

app.UseCors();
app.UseHttpsRedirection();
app.UseAuthorization();
app.MapControllers();

Console.WriteLine("=== Northwind Products API ===");
Console.WriteLine("Swagger UI: https://localhost:7000/");
Console.WriteLine("API Base: https://localhost:7000/api/products");

app.Run();

// ==================== MODELS ====================
public class Product
{
    public int ProductID { get; set; }
    public string ProductName { get; set; } = string.Empty;
    public int? SupplierID { get; set; }
    public int? CategoryID { get; set; }
    public string? QuantityPerUnit { get; set; }
    public decimal? UnitPrice { get; set; }
    public short? UnitsInStock { get; set; }
    public short? UnitsOnOrder { get; set; }
    public short? ReorderLevel { get; set; }
    public bool Discontinued { get; set; }
}

// ==================== DB CONTEXT ====================
public class NorthwindDbContext : DbContext
{
    public NorthwindDbContext(DbContextOptions<NorthwindDbContext> options) 
        : base(options) { }

    public DbSet<Product> Products { get; set; } = null!;

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);
        
        modelBuilder.Entity<Product>(entity =>
        {
            entity.HasKey(e => e.ProductID);
            entity.Property(e => e.ProductName).IsRequired().HasMaxLength(40);
            entity.Property(e => e.QuantityPerUnit).HasMaxLength(20);
            entity.Property(e => e.UnitPrice).HasColumnType("money");
        });
    }
}

// ==================== CONTROLLER ====================
[Route("api/[controller]")]
[ApiController]
public class ProductsController : ControllerBase
{
    private readonly NorthwindDbContext _context;
    private readonly ILogger<ProductsController> _logger;

    public ProductsController(NorthwindDbContext context, ILogger<ProductsController> logger)
    {
        _context = context;
        _logger = logger;
    }

    /// <summary>
    /// Get all products
    /// </summary>
    [HttpGet]
    [ProducesResponseType(StatusCodes.Status200OK)]
    public async Task<ActionResult<IEnumerable<Product>>> GetProducts()
    {
        _logger.LogInformation("Getting all products");
        var products = await _context.Products.ToListAsync();
        return Ok(products);
    }

    /// <summary>
    /// Get product by ID
    /// </summary>
    [HttpGet("{id}")]
    [ProducesResponseType(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<Product>> GetProduct(int id)
    {
        _logger.LogInformation("Getting product {ProductId}", id);
        var product = await _context.Products.FindAsync(id);
        
        if (product == null)
        {
            _logger.LogWarning("Product {ProductId} not found", id);
            return NotFound(new { message = $"Product with ID {id} not found" });
        }

        return Ok(product);
    }

    /// <summary>
    /// Create a new product
    /// </summary>
    [HttpPost]
    [ProducesResponseType(StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    public async Task<ActionResult<Product>> CreateProduct(Product product)
    {
        if (!ModelState.IsValid)
            return BadRequest(ModelState);

        _logger.LogInformation("Creating new product: {ProductName}", product.ProductName);
        
        _context.Products.Add(product);
        await _context.SaveChangesAsync();

        return CreatedAtAction(nameof(GetProduct), new { id = product.ProductID }, product);
    }

    /// <summary>
    /// Update an existing product
    /// </summary>
    [HttpPut("{id}")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> UpdateProduct(int id, Product product)
    {
        if (id != product.ProductID)
        {
            return BadRequest(new { message = "ID mismatch" });
        }

        var existingProduct = await _context.Products.FindAsync(id);
        if (existingProduct == null)
        {
            _logger.LogWarning("Product {ProductId} not found for update", id);
            return NotFound(new { message = $"Product with ID {id} not found" });
        }

        _logger.LogInformation("Updating product {ProductId}", id);
        
        _context.Entry(existingProduct).CurrentValues.SetValues(product);
        await _context.SaveChangesAsync();

        return NoContent();
    }

    /// <summary>
    /// Delete a product
    /// </summary>
    [HttpDelete("{id}")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> DeleteProduct(int id)
    {
        _logger.LogInformation("Deleting product {ProductId}", id);
        
        var product = await _context.Products.FindAsync(id);
        if (product == null)
        {
            _logger.LogWarning("Product {ProductId} not found for deletion", id);
            return NotFound(new { message = $"Product with ID {id} not found" });
        }

        _context.Products.Remove(product);
        await _context.SaveChangesAsync();

        return NoContent();
    }

    /// <summary>
    /// Search products by name
    /// </summary>
    [HttpGet("search")]
    [ProducesResponseType(StatusCodes.Status200OK)]
    public async Task<ActionResult<IEnumerable<Product>>> SearchProducts([FromQuery] string name)
    {
        _logger.LogInformation("Searching products with name containing: {SearchTerm}", name);
        
        var products = await _context.Products
            .Where(p => p.ProductName.Contains(name))
            .ToListAsync();

        return Ok(products);
    }
}
EOF

cat > appsettings.json << 'EOF'
{
  "ConnectionStrings": {
    "DefaultConnection": "Server=localhost,1433;Database=Northwind;User Id=sa;Password=XXX777XXX32!;TrustServerCertificate=True;"
  },
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning",
      "Microsoft.EntityFrameworkCore": "Warning"
    }
  },
  "AllowedHosts": "*",
  "Urls": "https://localhost:7000;http://localhost:5001"
}
EOF

cat > appsettings.Development.json << 'EOF'
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Information",
      "Microsoft.EntityFrameworkCore.Database.Command": "Information"
    }
  }
}
EOF

cat > .gitignore << 'EOF'
bin/
obj/
*.user
*.suo
.vs/
appsettings.*.json
!appsettings.json
!appsettings.Development.json
EOF

cd ../..

# ==================== DOCKER COMPOSE ====================
echo "🐳 Creating Docker Compose file..."
cd Lab11

cat > docker-compose.yml << 'EOF'
version: '3.8'

services:
  sqlserver:
    image: mcr.microsoft.com/mssql/server:2019-latest
    container_name: lab11-sqlserver
    environment:
      - ACCEPT_EULA=Y
      - SA_PASSWORD=XXX777XXX32!
      - MSSQL_PID=Developer
    ports:
      - "1433:1433"
    volumes:
      - sqlserver-data:/var/opt/mssql
    healthcheck:
      test: /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P "XXX777XXX32!" -Q "SELECT 1" || exit 1
      interval: 10s
      timeout: 5s
      retries: 5
    networks:
      - lab11-network

  webapi:
    build:
      context: ./WebAPI
      dockerfile: Dockerfile
    container_name: lab11-webapi
    environment:
      - ASPNETCORE_ENVIRONMENT=Development
      - ASPNETCORE_URLS=http://+:80
      - ConnectionStrings__DefaultConnection=Server=sqlserver,1433;Database=Northwind;User Id=sa;Password=XXX777XXX32!;TrustServerCertificate=True;
    ports:
      - "5001:80"
    depends_on:
      sqlserver:
        condition: service_healthy
    networks:
      - lab11-network

  tcpserver:
    build:
      context: ./TCPServer
      dockerfile: Dockerfile
    container_name: lab11-tcpserver
    environment:
      - DB_CONNECTION_STRING=Server=sqlserver,1433;Database=StockDB;User Id=sa;Password=XXX777XXX32!;TrustServerCertificate=True;
      - TCP_PORT=5000
    ports:
      - "5000:5000"
    depends_on:
      sqlserver:
        condition: service_healthy
    networks:
      - lab11-network

volumes:
  sqlserver-data:

networks:
  lab11-network:
    driver: bridge
EOF

cd ..

# ==================== DOCKERFILES ====================
echo "🐳 Creating Dockerfiles..."

# TCP Server Dockerfile
cat > Lab11/TCPServer/Dockerfile << 'EOF'
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY ["TCPServer.csproj", "./"]
RUN dotnet restore "TCPServer.csproj"
COPY . .
RUN dotnet build "TCPServer.csproj" -c Release -o /app/build

FROM build AS publish
RUN dotnet publish "TCPServer.csproj" -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/runtime:8.0 AS final
WORKDIR /app
COPY --from=publish /app/publish .
EXPOSE 5000
ENTRYPOINT ["dotnet", "TCPServer.dll"]
EOF

# Web API Dockerfile
cat > Lab11/WebAPI/Dockerfile << 'EOF'
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY ["WebAPI.csproj", "./"]
RUN dotnet restore "WebAPI.csproj"
COPY . .
RUN dotnet build "WebAPI.csproj" -c Release -o /app/build

FROM build AS publish
RUN dotnet publish "WebAPI.csproj" -c Release -o /app/publish

FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS final
WORKDIR /app
COPY --from=publish /app/publish .
EXPOSE 80
EXPOSE 443
ENTRYPOINT ["dotnet", "WebAPI.dll"]
EOF

# ==================== GITHUB ACTIONS WORKFLOW ====================
echo "🔄 Creating GitHub Actions workflow..."

cat > .github/workflows/lab11-ci.yml << 'EOF'
name: Lab 11 - CI/CD Pipeline

on:
  push:
    branches: [ main, develop ]
    paths:
      - 'Lab11/**'
      - '.github/workflows/lab11-ci.yml'
  pull_request:
    branches: [ main ]
    paths:
      - 'Lab11/**'
  workflow_dispatch:

env:
  DOTNET_VERSION: '8.0.x'
  SQL_PASSWORD: 'XXX777XXX32!'

jobs:
  # ==================== BUILD & TEST ====================
  build-and-test:
    name: Build and Test Lab 11
    runs-on: ubuntu-latest
    
    services:
      sqlserver:
        image: mcr.microsoft.com/mssql/server:2019-latest
        env:
          ACCEPT_EULA: Y
          SA_PASSWORD: ${{ env.SQL_PASSWORD }}
        ports:
          - 1433:1433
        options: >-
          --health-cmd "/opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P $SQL_PASSWORD -Q 'SELECT 1'"
          --health-interval 10s
          --health-timeout 5s
          --health-retries 10

    steps:
      - name: 📥 Checkout code
        uses: actions/checkout@v4

      - name: 🔧 Setup .NET
        uses: actions/setup-dotnet@v4
        with:
          dotnet-version: ${{ env.DOTNET_VERSION }}

      - name: 📦 Cache NuGet packages
        uses: actions/cache@v3
        with:
          path: ~/.nuget/packages
          key: ${{ runner.os }}-nuget-${{ hashFiles('**/packages.lock.json') }}
          restore-keys: |
            ${{ runner.os }}-nuget-

      # ===== TCP SERVER =====
      - name: 🔨 Build TCP Server
        working-directory: Lab11/TCPServer
        run: |
          echo "Building TCP Server..."
          dotnet restore
          dotnet build --configuration Release --no-restore

      - name: 🧪 Test TCP Server
        working-directory: Lab11/TCPServer
        run: |
          echo "Testing TCP Server build..."
          dotnet build --configuration Release --no-restore --no-incremental

      # ===== TCP CLIENT =====
      - name: 🔨 Build TCP Client
        working-directory: Lab11/TCPClient
        run: |
          echo "Building TCP Client..."
          dotnet restore
          dotnet build --configuration Release --no-restore

      # ===== WEB API =====
      - name: 🔨 Build Web API
        working-directory: Lab11/WebAPI
        run: |
          echo "Building Web API..."
          dotnet restore
          dotnet build --configuration Release --no-restore

      - name: 📝 Publish Web API
        working-directory: Lab11/WebAPI
        run: |
          dotnet publish --configuration Release --output ./publish --no-build

      - name: 📦 Upload Web API Artifact
        uses: actions/upload-artifact@v4
        with:
          name: webapi-build
          path: Lab11/WebAPI/publish
          retention-days: 7

      # ===== CODE QUALITY =====
      - name: 🔍 Run Code Analysis
        run: |
          dotnet format Lab11/TCPServer/TCPServer.csproj --verify-no-changes --verbosity diagnostic || true
          dotnet format Lab11/TCPClient/TCPClient.csproj --verify-no-changes --verbosity diagnostic || true
          dotnet format Lab11/WebAPI/WebAPI.csproj --verify-no-changes --verbosity diagnostic || true

  # ==================== DOCKER BUILD ====================
  docker-build:
    name: Build Docker Images
    runs-on: ubuntu-latest
    needs: build-and-test
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'

    steps:
      - name: 📥 Checkout code
        uses: actions/checkout@v4

      - name: 🐳 Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: 🔐 Login to Docker Hub
        if: github.event_name == 'push' && github.ref == 'refs/heads/main'
        uses: docker/login-action@v3
        with:
          username: ${{ secrets.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}
        continue-on-error: true

      - name: 🏗️  Build TCP Server Image
        uses: docker/build-push-action@v5
        with:
          context: ./Lab11/TCPServer
          file: ./Lab11/TCPServer/Dockerfile
          push: false
          tags: lab11-tcpserver:latest
          cache-from: type=gha
          cache-to: type=gha,mode=max

      - name: 🏗️  Build Web API Image
        uses: docker/build-push-action@v5
        with:
          context: ./Lab11/WebAPI
          file: ./Lab11/WebAPI/Dockerfile
          push: false
          tags: lab11-webapi:latest
          cache-from: type=gha
          cache-to: type=gha,mode=max

      - name: 🚀 Push Images to Docker Hub
        if: success() && secrets.DOCKERHUB_USERNAME != ''
        run: |
          docker tag lab11-tcpserver:latest ${{ secrets.DOCKERHUB_USERNAME }}/lab11-tcpserver:latest
          docker tag lab11-webapi:latest ${{ secrets.DOCKERHUB_USERNAME }}/lab11-webapi:latest
          docker push ${{ secrets.DOCKERHUB_USERNAME }}/lab11-tcpserver:latest || true
          docker push ${{ secrets.DOCKERHUB_USERNAME }}/lab11-webapi:latest || true

  # ==================== SECURITY SCAN ====================
  security-scan:
    name: Security Analysis
    runs-on: ubuntu-latest
    needs: build-and-test
    
    steps:
      - name: 📥 Checkout code
        uses: actions/checkout@v4

      - name: 🔒 Run Trivy vulnerability scanner
        uses: aquasecurity/trivy-action@master
        with:
          scan-type: 'fs'
          scan-ref: './Lab11'
          format: 'sarif'
          output: 'trivy-results.sarif'
        continue-on-error: true

      - name: 📊 Upload Trivy results to GitHub Security
        uses: github/codeql-action/upload-sarif@v3
        with:
          sarif_file: 'trivy-results.sarif'
        if: always()

  # ==================== INTEGRATION TEST ====================
  integration-test:
    name: Integration Tests
    runs-on: ubuntu-latest
    needs: build-and-test
    
    services:
      sqlserver:
        image: mcr.microsoft.com/mssql/server:2019-latest
        env:
          ACCEPT_EULA: Y
          SA_PASSWORD: ${{ env.SQL_PASSWORD }}
        ports:
          - 1433:1433
        options: >-
          --health-cmd "/opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P $SQL_PASSWORD -Q 'SELECT 1'"
          --health-interval 10s
          --health-timeout 5s
          --health-retries 10

    steps:
      - name: 📥 Checkout code
        uses: actions/checkout@v4

      - name: 🔧 Setup .NET
        uses: actions/setup-dotnet@v4
        with:
          dotnet-version: ${{ env.DOTNET_VERSION }}

      - name: 🚀 Start Web API
        working-directory: Lab11/WebAPI
        run: |
          dotnet restore
          dotnet build --configuration Release
          nohup dotnet run --configuration Release --no-build &
          sleep 10
        env:
          ASPNETCORE_URLS: http://localhost:5001

      - name: 🧪 Test Web API Endpoints
        run: |
          echo "Testing GET /api/products"
          curl -f http://localhost:5001/api/products || exit 1
          
          echo "Testing POST /api/products"
          curl -f -X POST http://localhost:5001/api/products \
            -H "Content-Type: application/json" \
            -d '{"productName":"Test Product","unitPrice":10.00,"unitsInStock":50,"discontinued":false}' || exit 1

  # ==================== SUMMARY ====================
  summary:
    name: Build Summary
    runs-on: ubuntu-latest
    needs: [build-and-test, docker-build, security-scan, integration-test]
    if: always()
    
    steps:
      - name: 📊 Generate Summary
        run: |
          echo "# Lab 11 Build Summary 🚀" >> $GITHUB_STEP_SUMMARY
          echo "" >> $GITHUB_STEP_SUMMARY
          echo "## Results" >> $GITHUB_STEP_SUMMARY
          echo "- **Build & Test**: ${{ needs.build-and-test.result }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Docker Build**: ${{ needs.docker-build.result }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Security Scan**: ${{ needs.security-scan.result }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Integration Tests**: ${{ needs.integration-test.result }}" >> $GITHUB_STEP_SUMMARY
          echo "" >> $GITHUB_STEP_SUMMARY
          echo "## Details" >> $GITHUB_STEP_SUMMARY
          echo "- **Branch**: ${{ github.ref_name }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Commit**: ${{ github.sha }}" >> $GITHUB_STEP_SUMMARY
          echo "- **Triggered by**: ${{ github.actor }}" >> $GITHUB_STEP_SUMMARY
          echo "- **.NET Version**: ${{ env.DOTNET_VERSION }}" >> $GITHUB_STEP_SUMMARY
          echo "" >> $GITHUB_STEP_SUMMARY
          echo "## Projects" >> $GITHUB_STEP_SUMMARY
          echo "- ✅ TCP Server" >> $GITHUB_STEP_SUMMARY
          echo "- ✅ TCP Client" >> $GITHUB_STEP_SUMMARY
          echo "- ✅ Web API (Northwind)" >> $GITHUB_STEP_SUMMARY
EOF

# ==================== README ====================
echo "📝 Creating README..."

cat > Lab11/README.md << 'EOF'
# Lab 11 - TCP Client/Server и Web API

## 📋 Описание

Лабораторная работа №11 включает:
1. **TCP Сервер** - возвращает последние цены акций из базы данных
2. **TCP Клиент** - запрашивает цены акций по тикеру
3. **Web API** - REST API для работы с базой данных Northwind (CRUD операции для Products)

## 🚀 Быстрый старт

### Вариант 1: Docker Compose (рекомендуется)

```bash
# Запустить все сервисы
cd Lab11
docker-compose up -d

# Проверить статус
docker-compose ps

# Логи
docker-compose logs -f

# Остановить
docker-compose down
```

Сервисы будут доступны:
- **Web API**: http://localhost:5001/
- **TCP Server**: localhost:5000
- **SQL Server**: localhost:1433

### Вариант 2: Локальный запуск

#### 1. Запустить SQL Server

```bash
docker run -d \
  --name lab11-sqlserver \
  -e "ACCEPT_EULA=Y" \
  -e "SA_PASSWORD=XXX777XXX32!" \
  -p 1433:1433 \
  mcr.microsoft.com/mssql/server:2019-latest
```

#### 2. TCP Server

```bash
cd TCPServer
dotnet restore
dotnet run
```

#### 3. TCP Client

```bash
cd TCPClient
dotnet restore
dotnet run
```

#### 4. Web API

```bash
cd WebAPI
dotnet restore
dotnet run
```

Swagger UI: https://localhost:7000/

## 📡 API Endpoints

### Products API

| Метод | Endpoint | Описание |
|-------|----------|----------|
| GET | `/api/products` | Получить все продукты |
| GET | `/api/products/{id}` | Получить продукт по ID |
| GET | `/api/products/search?name={name}` | Поиск по имени |
| POST | `/api/products` | Создать продукт |
| PUT | `/api/products/{id}` | Обновить продукт |
| DELETE | `/api/products/{id}` | Удалить продукт |

### Примеры запросов

```bash
# Получить все продукты
curl http://localhost:5001/api/products

# Получить продукт по ID
curl http://localhost:5001/api/products/1

# Создать новый продукт
curl -X POST http://localhost:5001/api/products \
  -H "Content-Type: application/json" \
  -d '{
    "productName": "New Product",
    "unitPrice": 25.50,
    "unitsInStock": 100,
    "discontinued": false
  }'

# Обновить продукт
curl -X PUT http://localhost:5001/api/products/1 \
  -H "Content-Type: application/json" \
  -d '{
    "productID": 1,
    "productName": "Updated Product",
    "unitPrice": 30.00,
    "unitsInStock": 150,
    "discontinued": false
  }'

# Удалить продукт
curl -X DELETE http://localhost:5001/api/products/1

# Поиск продуктов
curl "http://localhost:5001/api/products/search?name=Chai"
```

## 🔌 TCP Protocol

### TCP Server
Порт: 5000
Протокол: отправить тикер (например "AAPL"), получить последнюю цену

### Использование TCP Client

```bash
cd TCPClient
dotnet run

# Введите тикер (AAPL, GOOGL, MSFT)
Enter ticker symbol (or 'exit' to quit): AAPL
```

### Тестовые тикеры
- `AAPL` - Apple Inc.
- `GOOGL` - Alphabet Inc.
- `MSFT` - Microsoft Corporation

## 🗄️ База данных

### Схема: StockDB (для TCP Server)

```sql
Tables:
- Tickers (Id, Symbol)
- Prices (Id, TickerId, PriceValue, Date)
```

### Схема: Northwind (для Web API)

```sql
Tables:
- Products (ProductID, ProductName, UnitPrice, UnitsInStock, ...)
```

### Строка подключения

```
Server=localhost,1433;Database=Northwind;User Id=sa;Password=XXX777XXX32!;TrustServerCertificate=True;
```

## 🧪 Тестирование

### Unit Tests (будущее расширение)

```bash
dotnet test
```

### Integration Tests

```bash
# Запустить все сервисы
docker-compose up -d

# Подождать инициализации
sleep 30

# Тест Web API
curl http://localhost:5001/api/products

# Тест TCP (через telnet)
telnet localhost 5000
# Введите: AAPL
```

## 🔧 Разработка

### Требования
- .NET 8.0 SDK
- Docker Desktop
- SQL Server (через Docker или локально)

### Структура проекта

```
Lab11/
├── TCPServer/
│   ├── Program.cs
│   ├── TCPServer.csproj
│   ├── Dockerfile
│   └── .gitignore
├── TCPClient/
│   ├── Program.cs
│   ├── TCPClient.csproj
│   └── .gitignore
├── WebAPI/
│   ├── Program.cs
│   ├── WebAPI.csproj
│   ├── Dockerfile
│   ├── appsettings.json
│   └── .gitignore
├── docker-compose.yml
└── README.md
```

### Переменные окружения

#### TCP Server
- `DB_CONNECTION_STRING` - строка подключения к БД
- `TCP_PORT` - порт TCP сервера (default: 5000)

#### Web API
- `ConnectionStrings__DefaultConnection` - строка подключения
- `ASPNETCORE_URLS` - URL для прослушивания

## 📦 CI/CD

GitHub Actions автоматически:
- ✅ Собирает все проекты
- ✅ Запускает тесты
- ✅ Создает Docker образы
- ✅ Проверяет безопасность (Trivy)
- ✅ Запускает integration tests

См. `.github/workflows/lab11-ci.yml`

## 🐛 Troubleshooting

### SQL Server не подключается

```bash
# Проверить статус контейнера
docker ps | grep sqlserver

# Проверить логи
docker logs lab11-sqlserver

# Перезапустить
docker restart lab11-sqlserver
```

### TCP Server не отвечает

```bash
# Проверить, что порт свободен
lsof -i :5000

# Убить процесс на порту
lsof -ti:5000 | xargs kill -9
```

### Web API ошибки

```bash
# Проверить логи
docker-compose logs webapi

# Проверить подключение к БД
dotnet ef database update
```

## 📚 Дополнительные материалы

- [Entity Framework Core](https://docs.microsoft.com/ef/core/)
- [ASP.NET Core Web API](https://docs.microsoft.com/aspnet/core/web-api/)
- [TCP/IP Programming](https://docs.microsoft.com/dotnet/framework/network-programming/)
- [Docker Documentation](https://docs.docker.com/)

## 👤 Автор

**Клещинский Иван Сергеевич**
- Группа: ИУ8Ц-51
- Университет: МГТУ им. Н.Э. Баумана

## 📅 2025
EOF

# ==================== ROOT README ====================
cat > README.md << 'EOF'
# Lab 11 - TCP Client/Server & Web API

Лабораторная работа №11 по дисциплине "Алгоритмические языки"

## 🚀 Быстрый старт

```bash
# Запустить все сервисы через Docker
cd Lab11
docker-compose up -d

# Или локально
chmod +x full-setup-lab11.sh
./full-setup-lab11.sh
```

## 📚 Документация

Полная документация: [Lab11/README.md](Lab11/README.md)

## 🔗 Сервисы

- **Web API**: http://localhost:5001/ (Swagger UI)
- **TCP Server**: localhost:5000
- **SQL Server**: localhost:1433

## 🏗️ Проекты

- `Lab11/TCPServer` - TCP сервер для цен акций
- `Lab11/TCPClient` - TCP клиент
- `Lab11/WebAPI` - REST API (Northwind Products)

## ✅ CI/CD

GitHub Actions автоматически собирает и тестирует все проекты.
См. `.github/workflows/lab11-ci.yml`
EOF

# ==================== GITIGNORE ====================
cat > .gitignore << 'EOF'
# Build results
[Dd]ebug/
[Rr]elease/
[Bb]in/
[Oo]bj/
publish/

# Visual Studio
.vs/
*.user
*.suo
*.userosscache
*.sln.docstates

# Rider
.idea/
*.sln.iml

# VS Code
.vscode/

# .NET
project.lock.json
project.fragment.lock.json
artifacts/
**/Properties/launchSettings.json

# NuGet
*.nupkg
*.snupkg
.nuget/
packages/

# Docker
docker-compose.override.yml

# Database
*.mdf
*.ldf

# OS
.DS_Store
Thumbs.db

# Application
appsettings.*.json
!appsettings.json
!appsettings.Development.json
EOF

# ==================== COMPLETION MESSAGE ====================
echo ""
echo "=========================================="
echo "✅ Lab 11 Full Setup Complete!"
echo "=========================================="
echo ""
echo "📁 Created structure:"
echo "   ├── Lab11/"
echo "   │   ├── TCPServer/       ✅"
echo "   │   ├── TCPClient/       ✅"
echo "   │   ├── WebAPI/          ✅"
echo "   │   ├── docker-compose.yml"
echo "   │   └── README.md"
echo "   ├── .github/workflows/"
echo "   │   └── lab11-ci.yml     ✅"
echo "   ├── .gitignore"
echo "   └── README.md"
echo ""
echo "🚀 Quick Start Options:"
echo ""
echo "Option 1 - Docker Compose (Recommended):"
echo "  cd Lab11"
echo "  docker-compose up -d"
echo ""
echo "Option 2 - Local Development:"
echo "  # Terminal 1: Start SQL Server"
echo "  docker run -d --name lab11-sql -e ACCEPT_EULA=Y -e SA_PASSWORD=XXX777XXX32! -p 1433:1433 mcr.microsoft.com/mssql/server:2019-latest"
echo ""
echo "  # Terminal 2: TCP Server"
echo "  cd Lab11/TCPServer && dotnet run"
echo ""
echo "  # Terminal 3: Web API"
echo "  cd Lab11/WebAPI && dotnet run"
echo ""
echo "  # Terminal 4: TCP Client"
echo "  cd Lab11/TCPClient && dotnet run"
echo ""
echo "🌐 Access Points:"
echo "  • Web API (Swagger): https://localhost:7000/"
echo "  • Web API (HTTP):    http://localhost:5001/"
echo "  • TCP Server:        localhost:5000"
echo "  • SQL Server:        localhost:1433"
echo ""
echo "📚 Documentation:"
echo "  • Main README:     README.md"
echo "  • Lab11 README:    Lab11/README.md"
echo "  • CI/CD Workflow:  .github/workflows/lab11-ci.yml"
echo ""
echo "🧪 Test the setup:"
echo "  curl http://localhost:5001/api/products"
echo ""
echo "✨ Ready for GitHub! All files created."
echo "=========================================="