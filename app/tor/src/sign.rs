//! ML-DSA-65 (FIPS 204): signatures that a quantum computer cannot forge.
//! Every ID has such a key next to its Ed25519 key, and both have to sign. The
//! key is its seed. It is worked out again for each use, and wiped after it.
use ml_dsa::{EncodedSignature, EncodedVerifyingKey, ExpandedSigningKey, MlDsa65, Signature, VerifyingKey};
use std::{panic::catch_unwind, slice};

const SEED: usize = 32;
const PUBLIC: usize = 1952;
const SIGNATURE: usize = 3309;
/// Comes before every message: signed as it is, with no context.
const PLAIN: [u8; 2] = [0, 0];

fn key(seed: &[u8]) -> Option<ExpandedSigningKey<MlDsa65>> {
    Some(ExpandedSigningKey::from_seed(&seed.try_into().ok()?))
}

fn good(public: &[u8], message: &[u8], signature: &[u8]) -> Option<bool> {
    let public = VerifyingKey::<MlDsa65>::decode(&EncodedVerifyingKey::<MlDsa65>::try_from(public).ok()?);
    let signature = Signature::<MlDsa65>::decode(&EncodedSignature::<MlDsa65>::try_from(signature).ok()?)?;
    Some(public.verify_with_context(message, &[], &signature))
}

/// The public key of a seed. 1 when it worked.
///
/// # Safety
/// `seed` has 32 bytes, and `public` has room for 1952.
#[no_mangle]
pub unsafe extern "C" fn nudge_dsa_public(seed: *const u8, public: *mut u8) -> i32 {
    if seed.is_null() || public.is_null() {
        return 0;
    }
    let (seed, out) = (slice::from_raw_parts(seed, SEED), slice::from_raw_parts_mut(public, PUBLIC));
    catch_unwind(move || {
        let made = key(seed)?.verifying_key().encode();
        Some(<[u8]>::to_vec(&made))
    })
    .ok()
    .flatten()
    .map_or(0, |made| {
        out.copy_from_slice(&made);
        1
    })
}

/// Signs. `random` are fresh random bytes. 1 when it worked.
///
/// # Safety
/// `seed` and `random` have 32 bytes, `message` has `length`, and `signature`
/// has room for 3309.
#[no_mangle]
pub unsafe extern "C" fn nudge_dsa_sign(
    seed: *const u8, random: *const u8, message: *const u8, length: usize, signature: *mut u8,
) -> i32 {
    if seed.is_null() || random.is_null() || message.is_null() || signature.is_null() {
        return 0;
    }
    let (seed, random) = (slice::from_raw_parts(seed, SEED), slice::from_raw_parts(random, SEED));
    let (message, out) =
        (slice::from_raw_parts(message, length), slice::from_raw_parts_mut(signature, SIGNATURE));
    catch_unwind(move || {
        let made = key(seed)?.sign_internal(&[&PLAIN, message], &random.try_into().ok()?).encode();
        Some(<[u8]>::to_vec(&made))
    })
    .ok()
    .flatten()
    .map_or(0, |made| {
        out.copy_from_slice(&made);
        1
    })
}

/// 1 when `signature` is good.
///
/// # Safety
/// `public` has 1952 bytes, `message` has `length`, and `signature` has 3309.
#[no_mangle]
pub unsafe extern "C" fn nudge_dsa_good(
    public: *const u8, message: *const u8, length: usize, signature: *const u8,
) -> i32 {
    if public.is_null() || message.is_null() || signature.is_null() {
        return 0;
    }
    let (public, message, signature) = (
        slice::from_raw_parts(public, PUBLIC),
        slice::from_raw_parts(message, length),
        slice::from_raw_parts(signature, SIGNATURE),
    );
    catch_unwind(|| good(public, message, signature)).ok().flatten().unwrap_or(false) as i32
}
