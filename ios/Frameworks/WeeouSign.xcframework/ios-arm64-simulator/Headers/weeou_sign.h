#ifndef WEEOU_SIGN_H
#define WEEOU_SIGN_H

#ifdef __cplusplus
extern "C" {
#endif

/* v1：所有设备共用一把密钥（兼容旧服务端） */
int weeou_sign(const char *method, const char *path,
               const char *query, const char *body, int body_len,
               char *out_buf);

/* v2：设备绑定。device_id_hex 为空时生成注册请求的签名；out_buf 至少 64 字节 */
int weeou_sign2(const char *device_id_hex, const char *device_key_hex,
                const char *method, const char *path,
                const char *query, const char *body, int body_len,
                char *out_buf);

#ifdef __cplusplus
}
#endif

#endif /* WEEOU_SIGN_H */
