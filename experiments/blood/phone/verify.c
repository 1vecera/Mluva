/* Checks an RS256 signature with the system's OpenSSL, for `phone.Signature`.
 * A Mac has no OpenSSL of its own, so there its Security framework does it. */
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
#elif defined(__APPLE__)
#include <Security/Security.h>
#include <string.h>

/* Writes the start of a DER element that holds `length` bytes, and returns its own size. */
static size_t der_start(uint8_t *out, uint8_t kind, size_t length) {
    out[0] = kind;
    if (length < 128) return out[1] = (uint8_t)length, 2;
    if (length < 256) return out[1] = 0x81, out[2] = (uint8_t)length, 3;
    return out[1] = 0x82, out[2] = (uint8_t)(length >> 8), out[3] = (uint8_t)length, 4;
}

/* A positive whole number; a leading zero keeps the sign bit clear. */
static size_t der_number(uint8_t *out, const uint8_t *number, size_t length) {
    while (length > 1 && !number[0]) number++, length--;
    size_t zero = number[0] >> 7, at = der_start(out, 0x02, length + zero);
    if (zero) out[at++] = 0;
    memcpy(out + at, number, length);
    return at + length;
}

/* The key in the form of PKCS #1, which is what the framework takes. */
static SecKeyRef public_key(const uint8_t *n, size_t n_length, const uint8_t *e, size_t e_length) {
    uint8_t numbers[1100], whole[1110];
    size_t inside = der_number(numbers, n, n_length);
    inside += der_number(numbers + inside, e, e_length);
    size_t at = der_start(whole, 0x30, inside);
    memcpy(whole + at, numbers, inside);
    const void *names[] = {kSecAttrKeyType, kSecAttrKeyClass}, *values[] = {kSecAttrKeyTypeRSA, kSecAttrKeyClassPublic};
    CFDictionaryRef kind = CFDictionaryCreate(NULL, names, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDataRef bytes = CFDataCreate(NULL, whole, (CFIndex)(at + inside));
    SecKeyRef key = kind && bytes ? SecKeyCreateWithData(bytes, kind, NULL) : NULL;
    if (kind) CFRelease(kind);
    if (bytes) CFRelease(bytes);
    return key;
}
#endif

/* Returns 1 when `signature` over `data` belongs to the RSA key with modulus `n` and exponent `e`. */
int32_t mluva_phone_rs256(const uint8_t *n, size_t n_length, const uint8_t *e, size_t e_length,
                          const uint8_t *data, size_t data_length, const uint8_t *signature,
                          size_t signature_length) {
    /* 2048 to 8192 bits, as the Rust server accepts. */
    if (n_length < 256 || n_length > 1024 || e_length < 1 || e_length > 8) return 0;
#ifdef __linux__
    EVP_PKEY *key = public_key(n, n_length, e, e_length);
    EVP_MD_CTX *context = EVP_MD_CTX_new();
    int valid = key && context && EVP_DigestVerifyInit(context, NULL, EVP_sha256(), NULL, key) == 1 &&
                EVP_DigestVerify(context, signature, signature_length, data, data_length) == 1;
    EVP_MD_CTX_free(context);
    EVP_PKEY_free(key);
    return valid;
#else
    SecKeyRef key = public_key(n, n_length, e, e_length);
    if (!key) return 0;
    CFDataRef text = CFDataCreate(NULL, data, (CFIndex)data_length), signed_by = CFDataCreate(NULL, signature, (CFIndex)signature_length);
    int valid = text && signed_by && SecKeyVerifySignature(key, kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256, text, signed_by, NULL);
    if (text) CFRelease(text);
    if (signed_by) CFRelease(signed_by);
    CFRelease(key);
    return valid;
#endif
}
