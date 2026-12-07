// Green app - version 2.0.0
// Deployed to an App Service slot to demonstrate blue/green swaps.
// The colour and version are baked into the build, so they travel with the code
// when slots are swapped. SLOT_NAME is a sticky app setting, so it stays with
// the slot - comparing the two shows exactly what a swap moves.

using System.Diagnostics;

const string Color = "green";
const string ColorHex = "#1f9d55";
const string Version = "2.0.0";

var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();

object GetInfo() => new
{
    color = Color,
    version = Version,
    slot = Environment.GetEnvironmentVariable("SLOT_NAME") ?? "local",
    host = Environment.GetEnvironmentVariable("WEBSITE_HOSTNAME") ?? "localhost",
    instance = Environment.GetEnvironmentVariable("WEBSITE_INSTANCE_ID") ?? Environment.MachineName,
    startedUtc = Process.GetCurrentProcess().StartTime.ToUniversalTime(),
};

// Used by App Service health checks and by the swap warm-up ping.
app.MapGet("/health", () => Results.Ok(new { status = "healthy", color = Color, version = Version }));

app.MapGet("/api/info", () => Results.Json(GetInfo()));

app.MapGet("/", () =>
{
    var slot = Environment.GetEnvironmentVariable("SLOT_NAME") ?? "local";
    var host = Environment.GetEnvironmentVariable("WEBSITE_HOSTNAME") ?? "localhost";
    var html = $$"""
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="utf-8">
          <title>{{Color.ToUpperInvariant()}} v{{Version}}</title>
          <style>
            body { margin: 0; min-height: 100vh; display: grid; place-items: center;
                   background: {{ColorHex}}; color: #fff; font-family: system-ui, sans-serif; }
            main { text-align: center; padding: 2rem; }
            h1 { font-size: 4rem; margin: 0 0 .5rem; }
            p { font-size: 1.2rem; margin: .3rem 0; }
            .pill { display: inline-block; background: rgba(0,0,0,.25); border-radius: 999px;
                    padding: .3rem 1rem; margin-top: 1rem; font-family: monospace; }
          </style>
        </head>
        <body>
          <main>
            <h1>{{Color.ToUpperInvariant()}}</h1>
            <p>Version {{Version}}</p>
            <p>This is the new release being validated before it goes live.</p>
            <div class="pill">slot: {{slot}} &middot; host: {{host}}</div>
          </main>
        </body>
        </html>
        """;
    return Results.Content(html, "text/html");
});

app.Run();
