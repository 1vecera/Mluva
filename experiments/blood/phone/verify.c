/* Checks an RS256 signature with the system's OpenSSL, for `phone.Signature`.
 * The only part of this package that differs between systems: a Mac has no OpenSSL of its own,
 * so there every signature is refused until this uses the Security framework. */
#include <stddef.h>
#include <stdint.h>

#ifdef __linux__
#include <openssl/bn.h>
#include <openssl/core_names.h>
#include <openssl/evp.h>
#include <openssl/param_build.h>

static EVP_PKEY *public_key(const uint8_t *n, size_t n_length, const uint8_t *e, size_t e_length) {
    EVP_PKEY *key = NULL;
    BIGNUM *modulus = BN_bin2bn(n, (int)n_length, NULL), *exponent = BN_bin2bn(e, (int)e_length, NULL);
    OSSL_PARAM_BLD *build = OSSL_PARAM_BLD_new();
    OSSL_PARAM *params = NULL;
    EVP_PKEY_CTX *context = EVP_PKEY_CTX_new_from_name(NULL, "RSA", NULL);
    if (modulus && exponent && build && context &&
        OSSL_PARAM_BLD_push_BN(build, OSSL_PKEY_PARAM_RSA_N, modulus) &&
        OSSL_PARAM_BLD_push_BN(build, OSSL_PKEY_PARAM_RSA_E, exponent) &&
        (params = OSSL_PARAM_BLD_to_param(build)) && EVP_PKEY_fromdata_init(context) == 1 &&
        EVP_PKEY_fromdata(context, &key, EVP_PKEY_PUBLIC_KEY, params) != 1)
        key = NULL;
    EVP_PKEY_CTX_free(context);
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(build);
    BN_free(exponent);
    BN_free(modulus);
    return key;
}
#endif

/* Returns 1 when `signature` over `data` belongs to the RSA key with modulus `n` and exponent `e`. */
int32_t mluva_phone_rs256(const uint8_t *n, size_t n_length, const uint8_t *e, size_t e_length,
                          const uint8_t *data, size_t data_length, const uint8_t *signature,
                          size_t signature_length) {
#ifdef __linux__
    /* 2048 to 8192 bits, as the Rust server accepts. */
    if (n_length < 256 || n_length > 1024 || e_length < 1 || e_length > 8) return 0;
    EVP_PKEY *key = public_key(n, n_length, e, e_length);
    EVP_MD_CTX *context = EVP_MD_CTX_new();
    int valid = key && context && EVP_DigestVerifyInit(context, NULL, EVP_sha256(), NULL, key) == 1 &&
                EVP_DigestVerify(context, signature, signature_length, data, data_length) == 1;
    EVP_MD_CTX_free(context);
    EVP_PKEY_free(key);
    return valid;
#else
    (void)n, (void)n_length, (void)e, (void)e_length, (void)data, (void)data_length, (void)signature, (void)signature_length;
    return 0;
#endif
}
