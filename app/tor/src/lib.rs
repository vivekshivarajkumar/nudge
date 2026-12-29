//! Tor for Nudge, by way of Arti. The app sees a tunnel on this phone, for
//! which it needs a password: `CONNECT host:port`, as with any web proxy. What
//! goes through is already encrypted for the server.
//!
//! Every name that the app gives gets paths of its own through Tor, so the
//! server sees another address for each mailbox. There is no way around Tor in
//! here: what cannot go through it is refused.
mod sign;

use arti_client::{
    config::TorClientConfigBuilder, isolation::StreamIsolation, BootstrapBehavior, IsolationToken,
    StreamPrefs, TorClient,
};
use base64::{engine::general_purpose::STANDARD, Engine};
use std::{
    collections::HashMap,
    ffi::{c_char, CStr},
    panic::catch_unwind,
    sync::{Arc, Mutex},
    time::Duration,
};
use tokio::{
    io::{copy_bidirectional, AsyncReadExt, AsyncWriteExt},
    net::{TcpListener, TcpStream},
    runtime::{Builder, Runtime},
    time::{sleep, timeout},
};
use tor_rtcompat::PreferredRuntime;

type Tor = Arc<TorClient<PreferredRuntime>>;

struct Running {
    runtime: Runtime,
    tor: Tor,
    port: u16,
}
static RUNNING: Mutex<Option<Running>> = Mutex::new(None);

const REFUSED: &[u8] = b"HTTP/1.1 407 No\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
const FAILED: &[u8] = b"HTTP/1.1 502 No\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";

/// Name, password, host and port of a `CONNECT`, or nothing.
fn asked(head: &str) -> Option<(String, String, String, u16)> {
    let mut lines = head.split("\r\n");
    let mut first = lines.next()?.split(' ');
    if first.next()? != "CONNECT" {
        return None;
    }
    let (host, port) = first.next()?.rsplit_once(':')?;
    let secret = lines.find_map(|l| {
        let (name, value) = l.split_once(':')?;
        name.eq_ignore_ascii_case("proxy-authorization").then(|| value.trim())
    })?;
    let plain = STANDARD.decode(secret.strip_prefix("Basic ")?).ok()?;
    let plain = String::from_utf8(plain).ok()?;
    let (name, password) = plain.split_once(':')?;
    Some((name.into(), password.into(), host.into(), port.parse().ok()?))
}

/// Takes the same time wherever the first difference is.
fn same(a: &str, b: &str) -> bool {
    a.len() == b.len() && a.bytes().zip(b.bytes()).fold(0, |d, (x, y)| d | (x ^ y)) == 0
}

type Paths = Arc<Mutex<HashMap<String, IsolationToken>>>;

async fn serve(mut app: TcpStream, tor: Tor, password: Arc<str>, paths: Paths) {
    let mut head = Vec::new();
    let read = timeout(Duration::from_secs(10), async {
        while !head.ends_with(b"\r\n\r\n") && head.len() < 4096 {
            head.push(app.read_u8().await.ok()?);
        }
        Some(())
    });
    if !matches!(read.await, Ok(Some(()))) {
        return;
    }
    let Some((name, given, host, port)) = std::str::from_utf8(&head).ok().and_then(asked) else {
        let _ = app.write_all(REFUSED).await;
        return;
    };
    // Other apps on this phone can knock here too.
    if !same(&given, &password) {
        let _ = app.write_all(REFUSED).await;
        return;
    }
    let path = *paths.lock().unwrap().entry(name).or_insert_with(IsolationToken::new);
    let mut prefs = StreamPrefs::new();
    prefs.set_isolation(StreamIsolation::builder().owner_token(path).build().expect("complete"));
    let Ok(mut out) = tor.connect_with_prefs((host.as_str(), port), &prefs).await else {
        let _ = app.write_all(FAILED).await;
        return;
    };
    let _ = app.set_nodelay(true);
    if app.write_all(b"HTTP/1.1 200 OK\r\n\r\n").await.is_ok() {
        let _ = copy_bidirectional(&mut app, &mut out).await;
    }
}

fn start(folder: &str, password: &str) -> Option<Running> {
    let _ = rustls::crypto::ring::default_provider().install_default();
    let runtime = Builder::new_multi_thread().worker_threads(2).enable_all().build().ok()?;
    let mut config = TorClientConfigBuilder::from_directories(
        format!("{folder}/state"),
        format!("{folder}/cache"),
    );
    // Android keeps other apps out of this folder. The folders above it are
    // not ours, and look wrong to Arti.
    config.storage().permissions().dangerously_trust_everyone();
    let config = config.build().ok()?;
    let (tor, listener) = runtime.block_on(async {
        let tor = TorClient::with_runtime(PreferredRuntime::current().ok()?)
            .config(config)
            .bootstrap_behavior(BootstrapBehavior::OnDemand)
            .create_unbootstrapped()
            .ok()?;
        Some((tor, TcpListener::bind(("127.0.0.1", 0)).await.ok()?))
    })?;
    let port = listener.local_addr().ok()?.port();
    let first = tor.clone();
    runtime.spawn(async move {
        while first.bootstrap().await.is_err() {
            sleep(Duration::from_secs(10)).await;
        }
    });
    let (each, password, paths) = (tor.clone(), Arc::from(password), Paths::default());
    runtime.spawn(async move {
        loop {
            match listener.accept().await {
                Ok((app, _)) => {
                    tokio::spawn(serve(app, each.clone(), Arc::clone(&password), paths.clone()));
                }
                Err(_) => sleep(Duration::from_millis(200)).await,
            }
        }
    });
    Some(Running { runtime, tor, port })
}

/// Starts Tor, or starts it again, and says at once where the tunnel is. 0
/// when it cannot. Connections wait in it until Tor is there.
///
/// # Safety
/// Both have to be texts that end with a zero.
#[no_mangle]
pub unsafe extern "C" fn nudge_tor_start(folder: *const c_char, password: *const c_char) -> u16 {
    if folder.is_null() || password.is_null() {
        return 0;
    }
    let (Ok(folder), Ok(password)) =
        (CStr::from_ptr(folder).to_str(), CStr::from_ptr(password).to_str())
    else {
        return 0;
    };
    nudge_tor_stop();
    catch_unwind(|| {
        let running = start(folder, password)?;
        let port = running.port;
        *RUNNING.lock().ok()? = Some(running);
        Some(port)
    })
    .ok()
    .flatten()
    .unwrap_or(0)
}

/// How far Tor is, from 0 to 100, and -1 when it is off.
#[no_mangle]
pub extern "C" fn nudge_tor_ready() -> i32 {
    catch_unwind(|| match RUNNING.lock() {
        Ok(r) => r.as_ref().map_or(-1, |r| {
            let s = r.tor.bootstrap_status();
            if s.ready_for_traffic() { 100 } else { (s.as_frac() * 99.0) as i32 }
        }),
        Err(_) => -1,
    })
    .unwrap_or(-1)
}

/// Ends every connection.
#[no_mangle]
pub extern "C" fn nudge_tor_stop() {
    let _ = catch_unwind(|| {
        let was = RUNNING.lock().ok().and_then(|mut r| r.take());
        if let Some(Running { runtime, tor, .. }) = was {
            drop(tor);
            // The files have to be free before the next start.
            runtime.shutdown_timeout(Duration::from_secs(2));
        }
    });
}
