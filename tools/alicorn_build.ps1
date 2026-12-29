# Asks the pinned Alicorn what a build needs. Dot-source this file.
# The contract is docs/build-contract.md in the Alicorn checkout.
function Get-AlicornBuildContract {
    param(
        [Parameter(Mandatory)][string]$AlicornRoot,
        [Parameter(Mandatory)]$Lock,
        [Parameter(Mandatory)][string]$Odin
    )
    $Head = (& git -C $AlicornRoot rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $Head -cne $Lock.alicorn.revision) {
        throw "Alicorn must be checked out at the locked revision $($Lock.alicorn.revision); found '$Head'."
    }
    $Pin = Get-Content -LiteralPath (Join-Path $AlicornRoot 'dependencies\odin-accesskit.json') -Raw | ConvertFrom-Json
    if ($Pin.repository -cne $Lock.accesskit_binding.repository -or $Pin.commit -cne $Lock.accesskit_binding.revision) {
        throw 'AliKit and Alicorn AccessKit binding pins disagree; update dependencies.lock.json deliberately.'
    }

    $Json = & (Join-Path $AlicornRoot 'tools\build.ps1') -PrintConfig -Odin $Odin
    $Contract = $Json | Out-String | ConvertFrom-Json
    if (-not $Contract -or $Contract.schemaVersion -ne 1) {
        throw "Unsupported Alicorn build contract schemaVersion '$($Contract.schemaVersion)'; this script reads version 1."
    }
    return $Contract
}

function Copy-AlicornRuntime {
    param([Parameter(Mandatory)]$Contract, [Parameter(Mandatory)][string]$Destination)
    foreach ($File in $Contract.runtimeFiles) {
        if (-not $File.source) { throw "Alicorn needs $($File.name), which was not found." }
        Copy-Item -LiteralPath $File.source -Destination (Join-Path $Destination $File.name) -Force
    }
}
