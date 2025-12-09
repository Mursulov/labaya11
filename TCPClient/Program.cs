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
