# MDM Android

Gerenciamento centralizado de celulares corporativos Android, hospedado em servidor próprio. O projeto é baseado no [Headwind MDM](https://h-mdm.com) Community e acrescenta um painel em português e um agente Android personalizado.

## Recursos

- Cadastro de celulares por QR code, com o agente como proprietário do dispositivo (*device owner*)
- Configurações separadas por setor, com aplicativos e restrições próprios
- Modo quiosque, com bloqueio da barra de status, das notificações e do botão Recentes
- Instalação e desinstalação remota de aplicativos
- Limpeza remota dos dados de um aplicativo
- Localização dos celulares no mapa
- Atualização do agente pelo próprio painel
- Comandos em tempo real por MQTT

## Arquitetura

```
Navegador ──── HTTP 8080 ────┐
                             ├── Tomcat (Headwind MDM + painel) ── PostgreSQL
Celulares ──── HTTP 8080 ────┤
          └─── MQTT 31000 ───┘
```

| Componente | Tecnologia |
|---|---|
| Servidor MDM | Headwind MDM 5.41.1 Community |
| Aplicação | OpenJDK 17 e Tomcat 9 |
| Banco de dados | PostgreSQL |
| Sistema operacional | Ubuntu Server ou Windows 11 com WSL2 |
| Agente | Headwind MDM Launcher 6.40 personalizado, Android 8.0 ou superior |

## Painel

Disponível em `http://IP_DO_SERVIDOR:8080/painel/`, com os mesmos usuários do Headwind.

| Tela | Função |
|---|---|
| Visão geral | Resumo dos dispositivos |
| Dispositivos | Lista, detalhes e ações em cada celular |
| Localização | Posição dos celulares no mapa |
| Configurações | Aplicativos, restrições e quiosque de cada setor |
| Aplicativos | Catálogo e versões dos APKs |
| Grupos | Organização dos dispositivos |
| Cadastrar celular | Geração do QR code |

## Agente

Aplicativo instalado no celular durante o cadastro. Aplica a configuração do setor, mantém os aplicativos atualizados e executa os comandos do painel:

| Comando | Ação |
|---|---|
| `configUpdated` | Sincroniza a configuração |
| `nardiniLocate` | Solicita a localização |
| `nardiniInstall` | Instala um aplicativo |
| `uninstallApp` | Desinstala um aplicativo |
| `clearAppData` | Limpa os dados de um aplicativo |
| `clearDownloadHistory` | Limpa o histórico de downloads |
| `reboot` | Reinicia o celular |
| `exitKiosk` | Sai do modo quiosque |
| `adminPanel` | Abre a tela de administrador |

Os comandos são enviados por `POST /rest/plugins/push/private/send`.

## Estrutura do repositório

| Diretório | Conteúdo |
|---|---|
| `servidor/` | Instalador, serviços do systemd, modelo de configuração e painel |
| `agente/fonte/` | Classes Java adicionadas ao agente |
| `agente/visual/` | Ícones e telas personalizadas |
| `agente/scripts/` | Download do código-base, compilação e geração do QR code |
| `windows/` | Inicialização do servidor em Windows com WSL2 |

## Requisitos do servidor

| | Teste | Produção |
|---|---|---|
| Memória | 8 GB | 16 GB |
| Disco | 20 GB livres | 100 GB livres em SSD |
| Rede | DHCP | IP fixo ou nome DNS |

Libere as portas TCP 8080 e 31000 para a rede dos celulares.

## Instalação

Alguns arquivos não são versionados e precisam ser adicionados a `servidor/pacote/` antes da instalação:

| Arquivo | Conteúdo | Obrigatório |
|---|---|---|
| `sistema/ROOT.war` | Servidor Headwind MDM 5.41.1 | Sim |
| `sistema/ROOT.xml.modelo` | Configuração do servidor | Sim |
| `sistema/tomcat.tar.gz` | Tomcat; se ausente, é baixado do site da Apache | Não |
| `banco/hmdm.sql.gz` | Cópia do banco de dados | Não, com `--sem-dados` |
| `arquivos/files.tar.gz` | APKs e imagens | Não, com `--sem-dados` |

Crie o arquivo de configuração a partir do exemplo e defina `hash.secret` e `mqtt.admin.password`:

```bash
cd servidor
cp pacote/sistema/ROOT.xml.modelo.exemplo pacote/sistema/ROOT.xml.modelo
nano pacote/sistema/ROOT.xml.modelo
sudo ./instalar.sh --endereco IP_DO_SERVIDOR -y
```

O endereço do servidor e a senha do banco são preenchidos pelo instalador.

| Opção | Função |
|---|---|
| `--endereco` | IP ou nome acessado pelos celulares |
| `--porta` | Altera a porta HTTP |
| `--ip-dinamico` | Atualiza o endereço quando o IP muda; somente para testes |
| `--sem-dados` | Instalação limpa, sem o banco do pacote |
| `--substituir` | Instala sobre um Headwind existente |
| `--abrir-firewall` | Libera as portas no `ufw` |

Verificação:

```bash
systemctl is-active postgresql tomcat9
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/painel/
```

O resultado esperado é `active` nos dois serviços e código HTTP `200`.

## Cadastro de um celular

1. Restaure o celular para as configurações de fábrica.
2. No painel, abra **Cadastrar celular** e selecione a configuração do setor.
3. Na tela de boas-vindas do Android, toque seis vezes no mesmo ponto para abrir o leitor de QR code.
4. Leia o código e conecte o celular à rede do servidor.
5. Acompanhe a entrada do celular em **Dispositivos**.

Cada celular deve estar vinculado a um único servidor.

## Compilação do agente

Requer JDK 17, Gradle 8.13 e Android SDK (plataforma 34). Antes de compilar, crie:

- `/root/nardini-hash.secret`, com o mesmo valor de `hash.secret` do servidor;
- `/root/nardini-signing.properties`, com `storeFile`, `storePassword`, `keyAlias` e `keyPassword`.

```bash
sudo agente/scripts/01-clone.sh
sudo agente/scripts/03-build.sh -PappId=com.exemplo.mdm -PverCode=15418
```

O diretório do código e o do SDK podem ser alterados pelas variáveis `NARDINI_SRC` e `ANDROID_HOME`.

## Publicação de uma nova versão do agente

1. Compile o APK com um `versionCode` maior que o atual e a mesma chave de assinatura.
2. Copie o arquivo para `/var/lib/tomcat9/work/files/`, com proprietário `tomcat`.
3. Em **Aplicativos**, cadastre a nova versão com o link `http://IP_DO_SERVIDOR:8080/files/ARQUIVO.apk`.
4. Selecione a nova versão na configuração do setor e salve.

## Operação

| Tarefa | Comando |
|---|---|
| Situação dos serviços | `systemctl status tomcat9 postgresql` |
| Reiniciar o servidor MDM | `sudo systemctl restart tomcat9` |
| Acompanhar os registros | `sudo journalctl -u tomcat9 -f` |
| Backup do banco | `sudo -u postgres pg_dump -Fc hmdm > hmdm.dump` |

Inclua no backup o diretório `/var/lib/tomcat9/work/files`, onde ficam os APKs, e a chave de assinatura do agente, guardada em local seguro.

## Segurança

- Senhas, chaves de assinatura, APKs do agente e cópias do banco não são versionados.
- O APK do agente contém um segredo compartilhado com o servidor e deve ser distribuído somente pela rede interna.
- Em produção, recomenda-se HTTPS e acesso ao painel restrito à rede administrativa.

## Licença

O agente é derivado do [hmdm-android](https://github.com/h-mdm/hmdm-android), da Headwind Solutions. A licença e os avisos originais estão em `agente/LICENSE` e `agente/NOTICE`.
