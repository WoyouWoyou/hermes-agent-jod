@{
    schema = 1

    layout = @{
        rootIsHermesHome = $true
        agentRel         = 'hermes-agent'
        venvRel          = 'hermes-agent\venv'
    }

    env = @{
        HF_HUB_OFFLINE = '1'
        UV_NO_INDEX    = '1'
        UV_OFFLINE     = '1'
        PIP_NO_INDEX   = '1'
    }

    components = @(
        @{
            id       = 'python'
            kind     = 'runtime'
            rel      = 'runtime\python'
            depends  = @()
            probe    = @{ type = 'file'; rel = 'python.exe' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'source'
            kind     = 'source'
            rel      = 'hermes-agent'
            depends  = @()
            probe    = @{ type = 'hermes-source' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'venv'
            kind     = 'venv'
            rel      = 'hermes-agent\venv'
            depends  = @('python', 'source', 'wheelhouse', 'bin')
            probe    = @{ type = 'venv-python' }
            install  = @{ type = 'uv-offline'; extras = @('all', 'voice'); wheelhouse = 'wheelhouse' }
            checksum = 'none'
            optional = $false
        }
        @{
            id       = 'node'
            kind     = 'runtime'
            rel      = 'runtime\node'
            depends  = @()
            probe    = @{ type = 'file'; rel = 'node.exe' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'git'
            kind     = 'runtime'
            rel      = 'runtime\git'
            depends  = @()
            probe    = @{ type = 'file'; rel = 'bin\bash.exe' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'bin'
            kind     = 'runtime'
            rel      = 'runtime\bin'
            depends  = @()
            probe    = @{ type = 'files'; rel = @('uv.exe', 'ffmpeg.exe') }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'node-tools'
            kind     = 'node-tool'
            rel      = 'node-tools'
            depends  = @('node')
            mirrorTo = 'node'
            probe    = @{ type = 'file'; rel = 'agent-browser.cmd' }
            install  = @{ type = 'npm-offline' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'playwright'
            kind     = 'browser'
            rel      = 'playwright'
            depends  = @('node-tools')
            env      = @{ PLAYWRIGHT_BROWSERS_PATH = '{self}' }
            probe    = @{ type = 'dir' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'whisper'
            kind     = 'model'
            rel      = 'models\huggingface'
            depends  = @()
            env      = @{ HF_HOME = '{root}\models' }
            probe    = @{ type = 'dir' }
            checksum = 'tree'
            optional = $true
        }
        @{
            id       = 'wheelhouse'
            kind     = 'wheelhouse'
            rel      = 'wheelhouse'
            depends  = @()
            probe    = @{ type = 'dir' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'app'
            kind     = 'app'
            rel      = 'app'
            depends  = @('node', 'source')
            probe    = @{ type = 'file'; rel = 'Easy-Hermes.exe' }
            checksum = 'tree'
            optional = $false
        }
        @{
            id       = 'config'
            kind     = 'config'
            rel      = 'config'
            depends  = @()
            probe    = @{ type = 'dir' }
            seed     = $true
            checksum = 'tree'
            optional = $false
        }
    )
}
