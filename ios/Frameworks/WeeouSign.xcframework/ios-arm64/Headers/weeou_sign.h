#ifndef WEEOU_SIGN_H
#define WEEOU_SIGN_H

#ifdef __cplusplus
extern "C" {
#endif

/* v2 + 第二签名头：一次生成两个头，写成 "X-Dusa\nX-Peus"；out_len 至少 160；ts<=0 时用本机时间 */
int weeou_sign3(const char *device_id_hex, const char *device_key_hex,
                const char *method, const char *path,
                const char *query, const char *body, int body_len,
                char *out_buf, int out_len, long long ts);

#ifdef __cplusplus
}
#endif

#endif /* WEEOU_SIGN_H */
