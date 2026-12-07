/*
 * Known-answer tests for the crypto primitives under secure VBAN, one line each, so a
 * miscompiled primitive is named directly (the Noise vectors only say "something differs").
 */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "monocypher.h"
#include "vban/vban_noise.h"
#include "kat_vectors.h"

static int g_fail;

static void kat(const char *name, const uint8_t *got, const uint8_t *want, size_t len)
{
    size_t i;
    if (!memcmp(got, want, len)) {
        printf("PASS %s\n", name);
        return;
    }
    ++g_fail;
    printf("FAIL %s\n  got  ", name);
    for (i = 0; i < len; ++i) printf("%02x", got[i]);
    printf("\n  want ");
    for (i = 0; i < len; ++i) printf("%02x", want[i]);
    printf("\n");
}

int main(void)
{
    uint8_t pat[300], o[64], k[32], pk[32], sh[32], ct[64 + 16], n24[24], mac[16], sk[64], sig[64], ok[1];
    crypto_blake2b_ctx c;
    size_t i;

    for (i = 0; i < sizeof(pat); ++i)
        pat[i] = (uint8_t)(i * 7 + 3);

    crypto_blake2b(o, 64, (const uint8_t *)"abc", 3);
    kat("blake2b-512 abc (RFC 7693)", o, kat_b2_abc, 64);
    crypto_blake2b(o, 64, pat, 300);
    kat("blake2b-512 300 bytes (3 blocks)", o, kat_b2_300, 64);
    crypto_blake2b_init(&c, 64);
    crypto_blake2b_update(&c, pat, 128);
    crypto_blake2b_update(&c, pat + 128, 64);
    crypto_blake2b_update(&c, pat + 192, 1);
    crypto_blake2b_final(&c, o);
    kat("blake2b-512 incremental 128+64+1", o, kat_b2_inc, 64);
    crypto_blake2b(o, 32, pat, 64);
    kat("blake2b-256 64 bytes", o, kat_b2_32, 32);

    memcpy(k, pat + 10, 32);
    crypto_x25519_public_key(pk, k);
    kat("x25519 public key", pk, kat_x_pub, 32);
    crypto_x25519(sh, pat + 50, pk);
    kat("x25519 shared secret", sh, kat_x_dh, 32);

    memcpy(n24, pat + 200, 24);
    crypto_chacha20_ietf(ct, pat, 64, k, n24, 7);
    kat("chacha20 (ietf) 64 bytes", ct, kat_chacha, 64);
    crypto_poly1305(mac, pat, 77, k);
    kat("poly1305 77 bytes", mac, kat_poly, 16);

    vban_noise_encrypt(k, 5, pat, 64, pat + 100, 64, ct);
    kat("aead, 64-byte ad, nonce 5", ct, kat_aead_ad, 80);
    vban_noise_encrypt(k, 0x0102030405060708ULL, NULL, 0, pat + 100, 11, ct);
    kat("aead, no ad, 64-bit nonce", ct, kat_aead_noad, 27);

    /* EdDSA (certificates) shares the curve25519 field arithmetic with X25519. */
    memcpy(o, pat + 20, 32);
    crypto_eddsa_key_pair(sk, pk, o);
    kat("eddsa public key", pk, kat_ed_pub, 32);
    crypto_eddsa_sign(sig, sk, pat, 100);
    kat("eddsa signature, 100 bytes", sig, kat_ed_sig, 64);
    ok[0] = (uint8_t)(crypto_eddsa_check(kat_ed_sig, kat_ed_pub, pat, 100) == 0);
    kat("eddsa check accepts the known signature", ok, (const uint8_t *)"\1", 1);
    ok[0] = (uint8_t)(crypto_eddsa_check(kat_ed_sig, kat_ed_pub, pat, 99) != 0);
    kat("eddsa check rejects a shorter message", ok, (const uint8_t *)"\1", 1);

    printf("%d failed\n", g_fail);
    return g_fail ? 1 : 0;
}
