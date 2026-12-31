//! StrongDesk: as versões novas vêm do portal da StronGiga, e não do GitHub do RustDesk.
//! O portal só diz qual é a versão mais recente para este computador. O que se instala tem de vir
//! assinado com a chave da StronGiga (ver `update_metadata`), que não está no portal nem no GitHub.

use hbb_common::{bail, ResultType};

const PORTAL: &str = "https://atualiza.sgweb.pt/strongdesk";

/// Intervalo entre perguntas ao portal.
#[cfg(not(target_os = "android"))]
pub const CHECK_INTERVAL: std::time::Duration = std::time::Duration::from_secs(60 * 60 * 6);
/// Menor no Android: o tempo em que o telemóvel dorme não conta.
#[cfg(target_os = "android")]
pub const CHECK_INTERVAL: std::time::Duration = std::time::Duration::from_secs(60 * 60);

/// Número da compilação no GitHub (o "#26"). 0 = compilada fora de lá: não procura versões.
pub fn build() -> u32 {
    option_env!("STRONGIGA_BUILD")
        .and_then(|b| b.trim().parse().ok())
        .unwrap_or(0)
}

/// "strongdesk" ou "strongdesk-qs", com "-android" nos telemóveis. Uma versão assinada para um não
/// serve nos outros.
pub fn channel() -> String {
    let name = crate::get_app_name().to_lowercase();
    if cfg!(target_os = "android") {
        format!("{name}-android")
    } else {
        name
    }
}

/// O ficheiro de uma versão é um instalador Inno Setup (res/instalador/StrongDesk.iss).
/// Pelo botão mostra o progresso e abre a janela no fim; a automática não mostra nada.
#[cfg(windows)]
pub fn installer_args(automatic: bool) -> &'static str {
    if !crate::is_custom_client() {
        "--update"
    } else if automatic {
        "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SEMJANELA=1"
    } else {
        "/SILENT /SUPPRESSMSGBOXES /NORESTART"
    }
}

/// Página de uma versão. É o endereço que a janela recebe.
fn page_prefix() -> String {
    format!("{PORTAL}/{}/", channel())
}

/// Pasta dos ficheiros de uma versão.
pub fn files_prefix(build: &str) -> String {
    format!("{PORTAL}/{}/{build}/", channel())
}

pub fn check_build_number(build: &str) -> ResultType<String> {
    if build.is_empty()
        || build.len() > 9
        || build.starts_with('0')
        || !build.bytes().all(|b| b.is_ascii_digit())
    {
        bail!("Invalid StrongDesk build number: {}", build);
    }
    Ok(build.to_owned())
}

/// O número da versão, a partir do endereço da página.
pub fn build_from_page_url(url: &str) -> ResultType<String> {
    match url.strip_prefix(page_prefix().as_str()) {
        Some(build) => check_build_number(build),
        None => bail!("Not a StrongDesk release page: {}", url),
    }
}

/// O nome do ficheiro a descarregar, se o endereço for mesmo de uma versão nossa.
pub fn file_name_from_download_url(url: &str) -> Option<String> {
    let rest = url.strip_prefix(format!("{PORTAL}/{}/", channel()).as_str())?;
    let (build, name) = rest.split_once('/')?;
    check_build_number(build).ok()?;
    let extension = if cfg!(target_os = "android") { ".apk" } else { ".exe" };
    let plain = name.ends_with(extension)
        && !name.starts_with('.')
        && name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'-'));
    plain.then(|| name.to_owned())
}

/// "Y" se a StronGiga desativou o programa neste PC, ou se foi copiado para cá sem instalador.
/// Sem resposta do portal fica como estava: uma falha nossa não pode parar os técnicos.
#[cfg(windows)]
const DISABLED: &str = "strongiga-desativado";

#[cfg(windows)]
pub fn disabled() -> bool {
    hbb_common::config::LocalConfig::get_option(DISABLED) == "Y"
}

/// Identifica este PC sem revelar nada dele. O mesmo cálculo está em res/instalador/StrongDesk.iss.
#[cfg(windows)]
fn machine() -> String {
    use sha2::{Digest, Sha256};
    let guid: String = winreg::RegKey::predef(winreg::enums::HKEY_LOCAL_MACHINE)
        .open_subkey("SOFTWARE\\Microsoft\\Cryptography")
        .and_then(|k| k.get_value("MachineGuid"))
        .unwrap_or_default();
    let hash = Sha256::digest(format!("strongdesk:{}", guid.to_lowercase()).as_bytes());
    hash.iter().map(|b| format!("{b:02x}")).collect()
}

/// Pergunta ao portal se há versão nova para este computador. Devolve a página dela, ou vazio.
#[cfg(any(windows, target_os = "android"))]
pub fn latest() -> ResultType<String> {
    use hbb_common::config::Config;

    if build() == 0 {
        return Ok(String::new());
    }
    #[cfg(windows)]
    let (id, installed, machine) = (
        if crate::is_server() {
            Config::get_id()
        } else {
            crate::ipc::get_id()
        },
        crate::platform::is_installed(),
        machine(),
    );
    // "Desativar" ainda não existe no Android: sem "maquina", o portal não responde "ativo".
    #[cfg(target_os = "android")]
    let (id, installed, machine) = (Config::get_id(), true, "");
    let url = format!("{PORTAL}/versao");
    let body = serde_json::json!({
        "canal": channel(),
        "versao": build(),
        "id": id,
        "computador": crate::common::hostname(),
        "instalado": installed,
        "maquina": machine,
    });
    let response = crate::hbbs_http::create_http_client_with_url_strict(&url)?
        .post(&url)
        .header("Accept", "application/json")
        .timeout(std::time::Duration::from_secs(20))
        .json(&body)
        .send()?;
    if !response.status().is_success() {
        bail!("StrongDesk update check failed: {}", response.status());
    }
    let answer: serde_json::Value = serde_json::from_slice(&response.bytes()?)?;
    #[cfg(windows)]
    if let Some(active) = answer["ativo"].as_bool() {
        let value = if active { "" } else { "Y" };
        if hbb_common::config::LocalConfig::get_option(DISABLED) != value {
            hbb_common::config::LocalConfig::set_option(DISABLED.to_owned(), value.to_owned());
        }
    }
    let Some(page) = answer["pagina"].as_str() else {
        return Ok(String::new());
    };
    // Só há APK para telemóveis de 64 bits.
    if cfg!(target_os = "android") && std::env::consts::ARCH != "aarch64" {
        return Ok(String::new());
    }
    // Nunca se volta a uma versão anterior.
    if build_from_page_url(page)?.parse::<u32>()? <= build() {
        return Ok(String::new());
    }
    Ok(page.to_owned())
}

/// As páginas de onde a versão portátil pode ir buscar o instalador, por ordem de preferência: a versão
/// mais recente para este computador e, na falta dela, a da própria compilação.
#[cfg(all(windows, target_arch = "x86_64"))]
pub fn installer_pages() -> Vec<String> {
    let mut pages = Vec::new();
    match latest() {
        Ok(page) if !page.is_empty() => pages.push(page),
        Ok(_) => {}
        Err(err) => hbb_common::log::warn!("Failed to ask for the latest version: {}", err),
    }
    if build() > 0 {
        pages.push(format!("{}{}", page_prefix(), build()));
    }
    pages
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_our_addresses() {
        *hbb_common::config::APP_NAME.write().unwrap() = "StrongDesk".to_owned();
        let page = "https://atualiza.sgweb.pt/strongdesk/strongdesk/";
        let file = "https://atualiza.sgweb.pt/strongdesk/strongdesk/";
        assert_eq!(build_from_page_url(&format!("{page}27")).unwrap(), "27");
        for bad in ["", "0", "027", "27/", "27?x", "../27", "1234567890", "a"] {
            assert!(build_from_page_url(&format!("{page}{bad}")).is_err());
        }
        assert!(build_from_page_url("https://atualiza.sgweb.pt/strongdesk/strongdesk-qs/27").is_err());
        assert_eq!(
            file_name_from_download_url(&format!("{file}27/StrongDesk-27.exe")).as_deref(),
            Some("StrongDesk-27.exe")
        );
        for bad in ["27/..exe/x.exe", "27/a\\b.exe", "27/a.bat", "x/a.exe", "27/.exe", "27/c:a.exe"] {
            assert!(file_name_from_download_url(&format!("{file}{bad}")).is_none());
        }
    }
}
