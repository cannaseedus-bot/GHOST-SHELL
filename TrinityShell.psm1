Import-Module ./Kuhul.psm1 -Force

class TrinityShell {
    [KuhulKernel]$Kernel
    [hashtable]$Manifest
    [hashtable]$Routes
    [hashtable]$Services
    [System.Net.HttpListener]$HttpListener
    [hashtable]$DNS
    [hashtable]$Lexicon
    hidden [hashtable]$Cache

    TrinityShell([hashtable]$manifest) {
        $this.Kernel = $Global:Kuhul
        $this.Manifest = $manifest
        $this.Routes = @{}
        $this.Services = @{}
        $this.DNS = @{}
        $this.Lexicon = @{}
        $this.Cache = @{}
        $this.ValidateManifest()
        $this.InitFromManifest()
    }

    [void]ValidateManifest() {
        $required = @('@context', '@identity', '@runtime')
        foreach ($field in $required) {
            if (-not $this.Manifest.ContainsKey($field)) {
                throw "XJSON LAW VIOLATION: Missing required field '$field'"
            }
        }
        if ($this.Manifest.'@context' -notmatch '^asx://trinity/') {
            throw "XJSON LAW VIOLATION: Invalid @context"
        }
    }

    [void]InitFromManifest() {
        if ($this.Manifest.'@schema'.'api'.'@routes') {
            foreach ($route in $this.Manifest.'@schema'.'api'.'@routes'.GetEnumerator()) {
                $this.Routes[$route.Key] = $route.Value
            }
        }
        if ($this.Manifest.'@services') {
            foreach ($service in $this.Manifest.'@services'.GetEnumerator()) {
                $this.Services[$service.Key] = @{ Config = $service.Value; Status = 'stopped'; Instance = $null }
            }
        }
        $this.DNS['localhost'] = '127.0.0.1'
        $this.DNS['kuhul'] = 'kernel://local'
        $this.DNS['trinity'] = 'shell://local'
    }

    [void]StartHttpServer([int]$port = 8080) {
        $this.HttpListener = [System.Net.HttpListener]::new()
        $this.HttpListener.Prefixes.Add("http://localhost:$port/")
        $this.HttpListener.Start()
        while ($this.HttpListener.IsListening) {
            $context = $this.HttpListener.GetContext()
            $this.HandleHttpRequest($context)
        }
    }

    [void]HandleHttpRequest($context) {
        $request = $context.Request
        $response = $context.Response
        $method = $request.HttpMethod
        $path = $request.Url.LocalPath
        $routeKey = "$method $path"
        $route = $this.FindRoute($routeKey)
        if (-not $route) {
            $this.SendResponse($response, @{ error = "Route not found: $routeKey" }, 404)
            return
        }
        $result = @{ ok = $true; route = $routeKey }
        $this.SendResponse($response, $result, 200)
    }

    [hashtable]FindRoute([string]$routeKey) {
        if ($this.Routes.ContainsKey($routeKey)) { return $this.Routes[$routeKey] }
        return $null
    }

    [void]SendResponse($response, $data, [int]$status = 200) {
        $json = $data | ConvertTo-Json -Depth 10
        $buffer = [System.Text.Encoding]::UTF8.GetBytes($json)
        $response.StatusCode = $status
        $response.ContentType = 'application/json'
        $response.ContentLength64 = $buffer.Length
        $response.OutputStream.Write($buffer, 0, $buffer.Length)
        $response.OutputStream.Close()
    }

    [void]RegisterCommand([string]$name, [string]$description, [scriptblock]$handler) {
        $this.Lexicon[$name] = @{ Description = $description; Handler = $handler }
    }

    [object]Execute([string]$command) {
        $parts = $command -split '\s+', 2
        $cmd = $parts[0]
        $args = if ($parts.Length -gt 1) { $parts[1] } else { $null }
        if ($this.Lexicon.ContainsKey($cmd)) { return & $this.Lexicon[$cmd].Handler $args }
        if ($cmd -match '^@') { return $this.Kernel.Sek($cmd.TrimStart('@'), @($args)) }
        throw "Unknown command: $cmd"
    }

    [void]InitDefaultLexicon() {
        $this.RegisterCommand('help', 'Show available commands', {
            $this.Lexicon.Keys
        })
        $this.RegisterCommand('status', 'Show system status', {
            @{
                Services = $this.Services.Keys
                Routes = $this.Routes.Count
                DNS = $this.DNS.Count
                Memory = $this.Kernel.Memory.Count
            } | ConvertTo-Json
        })
    }
}

function New-TrinityShell {
    param([Parameter(Mandatory)][string]$ManifestPath)
    $manifestJson = Get-Content $ManifestPath -Raw | ConvertFrom-Json -AsHashtable
    $shell = [TrinityShell]::new($manifestJson)
    $shell.InitDefaultLexicon()
    return $shell
}

function Start-TrinityServer {
    param([Parameter(Mandatory)][string]$ManifestPath, [int]$Port = 8080)
    $shell = New-TrinityShell -ManifestPath $ManifestPath
    $shell.StartHttpServer($Port)
}

function Start-TrinityREPL {
    param([Parameter(Mandatory)][string]$ManifestPath)
    $shell = New-TrinityShell -ManifestPath $ManifestPath
    while ($true) {
        $input = Read-Host "`n⟁ trinity"
        if ($input -eq 'exit') { break }
        $result = $shell.Execute($input)
        if ($result) { Write-Host $result -ForegroundColor Green }
    }
}

Export-ModuleMember -Function New-TrinityShell, Start-TrinityServer, Start-TrinityREPL
