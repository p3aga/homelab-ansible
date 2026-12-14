# AGENTS.md

Guia de referência para agentes de IA e desenvolvedores trabalhando no repositório `homelab-ansible`.

## Visão Geral

Repositório Ansible responsável pelo provisionamento e configuração automatizada do servidor homelab rodando **Fedora** (host atual: `thinkcentre-v530s`).

- **Stack principal:** Ansible (`ansible-core 2.22.0`), DNF, `systemd`, Podman, Cockpit e Tailscale.
- **Ambiente local:** virtualenv Python em `.venv/` com dependências e ferramentas de desenvolvimento/qualidade descritas em `requirements.txt` (`ansible-dev-tools`, `ansible-lint`, `yamllint`, `molecule`).

## Estrutura do Projeto

```text
homelab-ansible/
├── ansible.cfg
├── inventory.yaml
├── playbook.yaml
├── requirements.txt
├── .gitignore
├── .nvim.lua
└── roles/
    ├── base/
    │   ├── handlers/
    │   │   └── main.yaml
    │   └── tasks/
    │       └── main.yaml
    └── tailscale/
        ├── files/
        │   └── tailscale.repo
        └── tasks/
            └── main.yaml
```

### Descrição dos Arquivos

- `ansible.cfg`: configurações padrão do Ansible (`inventory = inventory.yaml`, `host_key_checking = False`, `log_path = ansible.log`).
- `inventory.yaml`: inventário YAML definindo o host `thinkcentre-v530s` em `all.hosts`.
- `playbook.yaml`: playbook principal (`Config homelab server`) que aplica as roles `base` e `tailscale` em `hosts: all`.
- `requirements.txt`: dependências Python do ambiente de automação e lint (instaladas em `.venv/`).
- `.nvim.lua`: configuração local do Neovim que associa `roles/*.ya?ml` e `playbooks/*.ya?ml` ao filetype `yaml.ansible` e inicializa o formatador `conform`.
- `.gitignore`: mantém `.venv` e `*.log` (incluindo `ansible.log`) fora do controle de versão.
- `roles/`: diretório onde residem os módulos (roles) reutilizáveis de configuração do homelab.

## O que cada Role faz

### `roles/base`

Prepara os pacotes fundamentais, suporte a containers, interface web administrativa e usuário principal do servidor.

- **`roles/base/tasks/main.yaml`**:
  - `Upgrade all packages`: executa `ansible.builtin.dnf` com `name: "*"` e `state: present` (usa `state: present` em vez de `latest` para manter conformidade com a regra `package-latest` do `ansible-lint`).
  - `Install base packages`: instala `vim` e `podman` via `ansible.builtin.dnf`.
  - `Install cockpit packages`: instala `cockpit` e `cockpit-podman` e notifica o handler `Start cockpit service`.
  - `Create base user`: cria/garante o usuário administrativo `henrick` com shell `/bin/bash`, participação no grupo `wheel` e senha configurada via hash SHA-512.
- **`roles/base/handlers/main.yaml`**:
  - `Start cockpit service`: habilita no boot e inicia o serviço `cockpit` via `ansible.builtin.systemd` (`state: started`, `enabled: true`).

### `roles/tailscale`

Configura o repositório oficial do Tailscale para Fedora e instala o cliente VPN mesh.

- **`roles/tailscale/files/tailscale.repo`**:
  - Definição do repositório RPM estável do Tailscale para Fedora (`$basearch`) com verificação GPG habilitada (`gpgcheck=1`, `repo_gpgcheck=1`).
- **`roles/tailscale/tasks/main.yaml`**:
  - `Copy tailscale repo file`: copia `tailscale.repo` para `/etc/yum.repos.d/tailscale.repo` com `owner: root`, `group: root` e `mode: '0644'`.
  - `Install tailscale`: atualiza o cache do DNF (`update_cache: true`) e instala o pacote `tailscale` com `state: present`.

## Como Adicionar Novos Módulos

Neste repositório, cada nova funcionalidade ou serviço do homelab deve ser encapsulada em uma **role** dentro de `roles/`.

### 1. Adicionando uma nova Role (`roles/<nome>/`)

1. **Crie a estrutura mínima da role:**
   ```text
   roles/<nome>/
   ├── tasks/
   │   └── main.yaml        # Obrigatório
   ├── handlers/
   │   └── main.yaml        # Opcional: para iniciar/reiniciar serviços
   ├── defaults/
   │   └── main.yaml        # Opcional: variáveis padrão com baixa precedência
   ├── files/               # Opcional: arquivos estáticos copiados com copy
   ├── templates/           # Opcional: templates Jinja2 (.j2)
   ├── vars/
   │   └── main.yaml        # Opcional: variáveis internas da role
   └── meta/
       └── main.yaml        # Opcional: metadados e dependências entre roles
   ```

2. **Escreva as tasks e handlers seguindo o padrão do projeto** (`---`, FQCN, `state: present`, `become: true` por task/handler):

   `roles/<nome>/tasks/main.yaml`:
   ```yaml
   ---
   - name: Install <service> package
     ansible.builtin.dnf:
       name: <package>
       state: present
     notify: Start <service> service
     become: true
   ```

   `roles/<nome>/handlers/main.yaml`:
   ```yaml
   ---
   - name: Start <service> service
     ansible.builtin.systemd:
       name: <service>
       state: started
       enabled: true
     become: true
   ```

3. **Registre a role em `playbook.yaml`**, respeitando a ordem de dependências (mantenha sempre após `base`):
   ```yaml
   ---
   - name: Config homelab server
     hosts: all
     roles:
       - base
       - tailscale
       - <nome>
   ```

4. **Parametrize variáveis quando necessário:**
   - Defina valores padrão seguros em `roles/<nome>/defaults/main.yaml`.
   - Sobrescritas específicas de ambiente ou servidor devem ir em `group_vars/` ou `host_vars/`.

5. **Valide antes de aplicar** com checagem de sintaxe e lint (ver seção de comandos abaixo).

6. **Atualize este `AGENTS.md`** documentando a nova role na seção *O que cada Role faz*.

### 2. Adicionando Collections / Módulos externos do Ansible

Quando os módulos de `ansible.builtin` não forem suficientes (por exemplo, `containers.podman` ou `community.general`):

1. Declare as collections necessárias em um arquivo `requirements.yml` na raiz do projeto:
   ```yaml
   ---
   collections:
     - name: containers.podman
     - name: community.general
   ```
2. Instale as collections no ambiente local:
   ```bash
   .venv/bin/ansible-galaxy collection install -r requirements.yml
   ```
3. Referencie os módulos externos sempre pelo **FQCN** completo (`<namespace>.<collection>.<module>`).

## Convenções e Boas Práticas

- **Extensão e cabeçalho YAML:** use sempre `.yaml` (não `.yml`) em playbooks, inventários e arquivos de roles, iniciando arquivos de playbook, tasks e handlers com `---`.
- **FQCN obrigatório:** utilize nomes totalmente qualificados para todos os módulos (ex.: `ansible.builtin.dnf`, `ansible.builtin.copy`, `ansible.builtin.systemd`, `ansible.builtin.user`).
- **Escalação de privilégios explícita:** declare `become: true` em cada task ou handler que exija privilégios `root` (não no nível do play em `playbook.yaml`).
- **Idempotência e conformidade com `ansible-lint`:**
  - Prefira `state: present` em vez de `state: latest` em instalações de pacotes.
  - Sempre defina `owner`, `group` e `mode` ao copiar arquivos com `ansible.builtin.copy` ou `ansible.builtin.template`.
  - Use `handlers` com `notify` para iniciar ou reiniciar serviços apenas quando houver mudança.
  - Evite `ansible.builtin.command` ou `ansible.builtin.shell`; quando inevitável, use `creates` ou `changed_when` para manter idempotência.
- **Segurança:** nunca versione senhas em texto plano, tokens ou chaves privadas no repositório (utilize `ansible-vault` ou hashes quando necessário); mantenha `ansible.log` e `.venv/` fora do git.
- **Commits:** utilize **Conventional Commits** (`feat:`, `fix:`, `docs:`, `chore:`, etc.).

## Comandos de Validação e Execução

- **Checagem de sintaxe:**
  ```bash
  .venv/bin/ansible-playbook --syntax-check playbook.yaml
  ```
- **Simulação (dry-run com diff):**
  ```bash
  .venv/bin/ansible-playbook --check --diff playbook.yaml
  ```
- **Execução completa:**
  ```bash
  .venv/bin/ansible-playbook playbook.yaml
  ```
- **Linting (quando instalado no ambiente):**
  ```bash
  ansible-lint
  yamllint .
  ```
