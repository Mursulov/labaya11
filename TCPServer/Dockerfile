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
