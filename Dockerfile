FROM mcr.microsoft.com/dotnet/sdk:11.0 AS build
WORKDIR /src
COPY app/ ./
RUN dotnet publish RepositorioTutorias.csproj -c Release -o /out

FROM mcr.microsoft.com/dotnet/aspnet:11.0
WORKDIR /app
COPY --from=build /out .
ENV ASPNETCORE_URLS=http://0.0.0.0:10000
EXPOSE 10000
ENTRYPOINT ["dotnet","RepositorioTutorias.dll"]
