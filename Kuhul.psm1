class KuhulKernel {
    [hashtable]$Memory
    [hashtable]$Registers
    [hashtable]$Functions
    [hashtable]$TensorMaps
    [System.Collections.Stack]$CallStack
    [hashtable]$ControlPlane

    KuhulKernel() {
        $this.Memory = @{}
        $this.Registers = @{}
        $this.Functions = @{}
        $this.TensorMaps = @{}
        $this.CallStack = [System.Collections.Stack]::new()
        $this.ControlPlane = @{ PC = 0; SP = 0; Flags = @{}; Mode = 'kernel' }
        $this.InitBuiltins()
    }

    [void]Pop([string]$symbol) {
        $this.CallStack.Push(@{ Symbol = $symbol; PC = $this.ControlPlane.PC; Frame = @{} })
        $this.ControlPlane.PC++
    }

    [void]Wo([string]$name, $value) {
        $frame = $this.CallStack.Peek()
        $frame.Frame[$name] = $value
    }

    [object]Yax([string]$path) {
        $parts = $path -split '\.'
        $current = $this.Memory
        foreach ($part in $parts) {
            if ($null -eq $current) { return $null }
            if ($current -is [hashtable]) { $current = $current[$part] }
            elseif ($current -is [array]) { $current = $current[[int]$part] }
            else { $current = $current.$part }
        }
        return $current
    }

    [void]Chen([string]$path, $value) {
        $parts = $path -split '\.'
        $current = $this.Memory
        for ($i = 0; $i -lt $parts.Length - 1; $i++) {
            $part = $parts[$i]
            if (-not $current.ContainsKey($part)) { $current[$part] = @{} }
            $current = $current[$part]
        }
        $current[$parts[-1]] = $value
    }

    [object]Xul() {
        $frame = $this.CallStack.Pop()
        return $frame.Result
    }

    [object]Sek([string]$operation, [array]$args) {
        if ($this.Functions.ContainsKey($operation)) { return $this.Call($operation, $args) }
        switch ($operation) {
            'add' { return $args[0] + $args[1] }
            'sub' { return $args[0] - $args[1] }
            'mul' { return $args[0] * $args[1] }
            'div' { return $args[0] / $args[1] }
            'eq' { return $args[0] -eq $args[1] }
            'gt' { return $args[0] -gt $args[1] }
            'lt' { return $args[0] -lt $args[1] }
            'now' { return [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
            'uuid' { return [guid]::NewGuid().ToString() }
            default { throw "Unknown operation: $operation" }
        }
    }

    [void]Define([string]$name, [string[]]$params, [scriptblock]$body) {
        $this.Functions[$name] = @{ Params = $params; Body = $body }
    }

    [object]Call([string]$name, [array]$args) {
        $func = $this.Functions[$name]
        if (-not $func) { throw "Unknown function: $name" }
        $this.Pop($name)
        for ($i = 0; $i -lt $func.Params.Length; $i++) { $this.Wo($func.Params[$i], $args[$i]) }
        $result = & $func.Body
        $frame = $this.CallStack.Peek()
        $frame.Result = $result
        return $this.Xul()
    }

    [string]TensorCreate([int[]]$shape, [string]$dtype = 'float32') {
        $id = "tensor_" + [guid]::NewGuid().ToString().Substring(0, 8)
        $size = 1; foreach ($dim in $shape) { $size *= $dim }
        $this.TensorMaps[$id] = @{ Shape = $shape; Dtype = $dtype; Size = $size; Data = [double[]]::new($size) }
        return $id
    }

    [void]TensorFill([string]$id, $value) {
        $tensor = $this.TensorMaps[$id]
        for ($i = 0; $i -lt $tensor.Size; $i++) { $tensor.Data[$i] = $value }
    }

    [object]ResolveValue($value) {
        if ($value -is [string] -and $value -match '\{\{(.+)\}\}') {
            $path = $Matches[1].Trim()
            if ($this.CallStack.Count -gt 0) {
                $frame = $this.CallStack.Peek()
                if ($frame.Frame.ContainsKey($path)) { return $frame.Frame[$path] }
            }
            return $this.Yax($path)
        }
        return $value
    }

    [bool]EvaluateCondition($condition) {
        if ($condition -is [hashtable] -and $condition.'@op') {
            $args = $condition.'@args' | ForEach-Object { $this.ResolveValue($_) }
            return $this.Sek($condition.'@op', $args)
        }
        return [bool]$this.ResolveValue($condition)
    }

    [object]ExecuteTensorOp([string]$op, $value) {
        switch ($op) {
            '@tensor.create' { return $this.TensorCreate($value.'@shape', $value.'@dtype') }
            '@tensor.fill' { $this.TensorFill($value.'@id', $value.'@value'); return $null }
            default { return $null }
        }
    }

    [object]ExecuteXJSON([hashtable]$xjson) {
        foreach ($key in $xjson.Keys) {
            if (-not $key.StartsWith('@')) { continue }
            $value = $xjson[$key]
            switch -Regex ($key) {
                '^@mem\.read$' { return $this.Yax($value.'@path') }
                '^@mem\.write$' { $this.Chen($value.'@path', $this.ResolveValue($value.'@value')); return $null }
                '^@call$' { $args = $value.'@args' | ForEach-Object { $this.ResolveValue($_) }; return $this.Call($value.'@function', $args) }
                '^@op$' { $args = $xjson.'@args' | ForEach-Object { $this.ResolveValue($_) }; return $this.Sek($value, $args) }
                '^@if$' {
                    $condition = $this.EvaluateCondition($value)
                    if ($condition) { return $this.ExecuteXJSON($xjson.'@then') }
                    if ($xjson.'@else') { return $this.ExecuteXJSON($xjson.'@else') }
                    return $null
                }
                '^@return$' { return $this.ResolveValue($value) }
                '^@tensor' { return $this.ExecuteTensorOp($key, $value) }
            }
        }
        return $null
    }

    [void]InitBuiltins() {
        $this.Chen('math.pi', [Math]::PI)
        $this.Chen('math.e', [Math]::E)
        $this.Chen('sys.version', '1.0.0')
    }
}

$Global:Kuhul = [KuhulKernel]::new()

function Invoke-Kuhul {
    param([Parameter(Mandatory)][hashtable]$XJSON)
    return $Global:Kuhul.ExecuteXJSON($XJSON)
}

Export-ModuleMember -Function Invoke-Kuhul -Variable Kuhul
