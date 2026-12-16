"""
Pelatihan Model Unsupervised LSTM Autoencoder (1 Layer, 16 Unit, Bottleneck 3)
Merujuk arsitektur Hammad, Iskandaryan, & Trilles (2023) untuk deteksi anomali
kebisingan perkotaan (point anomaly & collective anomaly) pada proyek GeoLeq.

Output: assets/models/lstm_autoencoder_weights.json (siap inferensi on-device Flutter).
"""

import json
import math
import os
import random

SEED = 42
random.seed(SEED)

SEQ_LEN = 8
HIDDEN_DIM = 16
LATENT_DIM = 3
SCALE_DBA = 10.0


def sigmoid(x):
    if x >= 0:
        z = math.exp(-x)
        return 1.0 / (1.0 + z)
    else:
        z = math.exp(x)
        return z / (1.0 + z)


def xavier(rows, cols):
    limit = math.sqrt(6.0 / (rows + cols))
    return [[random.uniform(-limit, limit) for _ in range(cols)] for _ in range(rows)]


def zeros(n):
    return [0.0] * n


def zeros_2d(rows, cols):
    return [[0.0] * cols for _ in range(rows)]


class LstmLayer:
    def __init__(self, in_dim, hidden_dim):
        self.in_dim = in_dim
        self.hidden_dim = hidden_dim
        # Gates order: f, i, c, o
        self.Wx = xavier(4 * hidden_dim, in_dim)
        self.Wh = xavier(4 * hidden_dim, hidden_dim)
        self.b = zeros(4 * hidden_dim)
        # Forget gate bias initialized to 1.0 for stable temporal memory
        for k in range(hidden_dim):
            self.b[k] = 1.0
        self.reset_grads()
        self.init_adam()

    def reset_grads(self):
        H, D = self.hidden_dim, self.in_dim
        self.dWx = zeros_2d(4 * H, D)
        self.dWh = zeros_2d(4 * H, H)
        self.db = zeros(4 * H)

    def init_adam(self):
        H, D = self.hidden_dim, self.in_dim
        self.mWx = zeros_2d(4 * H, D)
        self.vWx = zeros_2d(4 * H, D)
        self.mWh = zeros_2d(4 * H, H)
        self.vWh = zeros_2d(4 * H, H)
        self.mb = zeros(4 * H)
        self.vb = zeros(4 * H)

    def forward(self, xs):
        H = self.hidden_dim
        h_prev = zeros(H)
        c_prev = zeros(H)
        cache = []
        hs = []

        for x in xs:
            pre = [0.0] * (4 * H)
            for g in range(4 * H):
                s = self.b[g]
                wx_row = self.Wx[g]
                for j in range(self.in_dim):
                    s += wx_row[j] * x[j]
                wh_row = self.Wh[g]
                for j in range(H):
                    s += wh_row[j] * h_prev[j]
                pre[g] = s

            f = [sigmoid(pre[k]) for k in range(H)]
            i = [sigmoid(pre[H + k]) for k in range(H)]
            g_cand = [math.tanh(pre[2 * H + k]) for k in range(H)]
            o = [sigmoid(pre[3 * H + k]) for k in range(H)]

            c = [f[k] * c_prev[k] + i[k] * g_cand[k] for k in range(H)]
            tanh_c = [math.tanh(c[k]) for k in range(H)]
            h = [o[k] * tanh_c[k] for k in range(H)]

            cache.append((x, h_prev, c_prev, f, i, g_cand, o, c, tanh_c))
            hs.append(h)
            h_prev = h
            c_prev = c

        return hs, cache

    def backward(self, dhs, cache):
        H, D = self.hidden_dim, self.in_dim
        T = len(cache)
        dh_next = zeros(H)
        dc_next = zeros(H)
        dxs = [None] * T

        for t in range(T - 1, -1, -1):
            x, h_prev, c_prev, f, i, g_cand, o, c, tanh_c = cache[t]
            dh = [dhs[t][k] + dh_next[k] for k in range(H)]

            do = [dh[k] * tanh_c[k] for k in range(H)]
            dc = [dh[k] * o[k] * (1.0 - tanh_c[k] * tanh_c[k]) + dc_next[k] for k in range(H)]

            df = [dc[k] * c_prev[k] for k in range(H)]
            di = [dc[k] * g_cand[k] for k in range(H)]
            dg = [dc[k] * i[k] for k in range(H)]

            dpre = [0.0] * (4 * H)
            for k in range(H):
                dpre[k] = df[k] * f[k] * (1.0 - f[k])
                dpre[H + k] = di[k] * i[k] * (1.0 - i[k])
                dpre[2 * H + k] = dg[k] * (1.0 - g_cand[k] * g_cand[k])
                dpre[3 * H + k] = do[k] * o[k] * (1.0 - o[k])

            dx = zeros(D)
            dh_prev = zeros(H)

            for r in range(4 * H):
                dp = dpre[r]
                self.db[r] += dp
                wx_row = self.Wx[r]
                dwx_row = self.dWx[r]
                for j in range(D):
                    dwx_row[j] += dp * x[j]
                    dx[j] += wx_row[j] * dp
                wh_row = self.Wh[r]
                dwh_row = self.dWh[r]
                for j in range(H):
                    dwh_row[j] += dp * h_prev[j]
                    dh_prev[j] += wh_row[j] * dp

            dxs[t] = dx
            dh_next = dh_prev
            dc_next = [dc[k] * f[k] for k in range(H)]

        return dxs

    def adam_step(self, lr, step_t, batch_size, beta1=0.9, beta2=0.999, eps=1e-8):
        H, D = self.hidden_dim, self.in_dim
        inv_b = 1.0 / batch_size
        b1_corr = 1.0 - beta1 ** step_t
        b2_corr = 1.0 - beta2 ** step_t
        for r in range(4 * H):
            g = max(-5.0, min(5.0, self.db[r] * inv_b))
            self.mb[r] = beta1 * self.mb[r] + (1.0 - beta1) * g
            self.vb[r] = beta2 * self.vb[r] + (1.0 - beta2) * g * g
            self.b[r] -= lr * (self.mb[r] / b1_corr) / (math.sqrt(self.vb[r] / b2_corr) + eps)

            for j in range(D):
                g = max(-5.0, min(5.0, self.dWx[r][j] * inv_b))
                self.mWx[r][j] = beta1 * self.mWx[r][j] + (1.0 - beta1) * g
                self.vWx[r][j] = beta2 * self.vWx[r][j] + (1.0 - beta2) * g * g
                self.Wx[r][j] -= lr * (self.mWx[r][j] / b1_corr) / (math.sqrt(self.vWx[r][j] / b2_corr) + eps)

            for j in range(H):
                g = max(-5.0, min(5.0, self.dWh[r][j] * inv_b))
                self.mWh[r][j] = beta1 * self.mWh[r][j] + (1.0 - beta1) * g
                self.vWh[r][j] = beta2 * self.vWh[r][j] + (1.0 - beta2) * g * g
                self.Wh[r][j] -= lr * (self.mWh[r][j] / b1_corr) / (math.sqrt(self.vWh[r][j] / b2_corr) + eps)
        self.reset_grads()


class DenseLayer:
    def __init__(self, in_dim, out_dim, use_tanh=False):
        self.in_dim = in_dim
        self.out_dim = out_dim
        self.use_tanh = use_tanh
        self.W = xavier(out_dim, in_dim)
        self.b = zeros(out_dim)
        self.reset_grads()
        self.mW = zeros_2d(out_dim, in_dim)
        self.vW = zeros_2d(out_dim, in_dim)
        self.mb = zeros(out_dim)
        self.vb = zeros(out_dim)

    def reset_grads(self):
        self.dW = zeros_2d(self.out_dim, self.in_dim)
        self.db = zeros(self.out_dim)

    def forward(self, x):
        out = []
        for r in range(self.out_dim):
            s = self.b[r]
            w_row = self.W[r]
            for j in range(self.in_dim):
                s += w_row[j] * x[j]
            out.append(math.tanh(s) if self.use_tanh else s)
        return out

    def backward(self, x, y, dy):
        dx = zeros(self.in_dim)
        for r in range(self.out_dim):
            d = dy[r] * (1.0 - y[r] * y[r]) if self.use_tanh else dy[r]
            self.db[r] += d
            w_row = self.W[r]
            dw_row = self.dW[r]
            for j in range(self.in_dim):
                dw_row[j] += d * x[j]
                dx[j] += w_row[j] * d
        return dx

    def adam_step(self, lr, step_t, batch_size, beta1=0.9, beta2=0.999, eps=1e-8):
        inv_b = 1.0 / batch_size
        b1_corr = 1.0 - beta1 ** step_t
        b2_corr = 1.0 - beta2 ** step_t
        for r in range(self.out_dim):
            g = max(-5.0, min(5.0, self.db[r] * inv_b))
            self.mb[r] = beta1 * self.mb[r] + (1.0 - beta1) * g
            self.vb[r] = beta2 * self.vb[r] + (1.0 - beta2) * g * g
            self.b[r] -= lr * (self.mb[r] / b1_corr) / (math.sqrt(self.vb[r] / b2_corr) + eps)
            for j in range(self.in_dim):
                g = max(-5.0, min(5.0, self.dW[r][j] * inv_b))
                self.mW[r][j] = beta1 * self.mW[r][j] + (1.0 - beta1) * g
                self.vW[r][j] = beta2 * self.vW[r][j] + (1.0 - beta2) * g * g
                self.W[r][j] -= lr * (self.mW[r][j] / b1_corr) / (math.sqrt(self.vW[r][j] / b2_corr) + eps)
        self.reset_grads()


def generate_normal_window():
    """Bangkitkan profil kebisingan perkotaan normal (ternormalisasi oleh SCALE_DBA)."""
    mode = random.random()
    seq = []
    if mode < 0.45:
        # Ambient stabil dengan jitter ringan (sigma ~ 0.8 - 1.5 dBA)
        offset = random.uniform(-0.18, 0.18)
        sigma = random.uniform(0.05, 0.14)
        for _ in range(SEQ_LEN):
            seq.append(offset + random.gauss(0.0, sigma))
    elif mode < 0.80:
        # Tren halus (mis. kendaraan mendekat/menjauh perlahan ±2.5 dBA dalam 8 detik)
        start = random.uniform(-0.18, 0.18)
        slope = random.uniform(-0.035, 0.035)
        sigma = random.uniform(0.04, 0.10)
        for t in range(SEQ_LEN):
            seq.append(start + slope * (t - SEQ_LEN / 2.0) + random.gauss(0.0, sigma))
    else:
        # Fluktuasi sinusoidal pelan (hum lingkungan normal)
        amp = random.uniform(0.05, 0.18)
        phase = random.uniform(0.0, 2.0 * math.pi)
        freq = random.uniform(0.25, 0.6)
        sigma = random.uniform(0.03, 0.08)
        for t in range(SEQ_LEN):
            seq.append(amp * math.sin(freq * t + phase) + random.gauss(0.0, sigma))
    return seq


def forward_autoencoder(enc, bottleneck, dec, out_proj, seq):
    enc_in = [[v] for v in seq]
    enc_hs, enc_cache = enc.forward(enc_in)
    z = bottleneck.forward(enc_hs[-1])
    dec_in = [z for _ in range(SEQ_LEN)]
    dec_hs, dec_cache = dec.forward(dec_in)
    preds = [out_proj.forward(h)[0] for h in dec_hs]
    return preds, (enc_hs, enc_cache, z, dec_hs, dec_cache)


def compute_rmse_dba(actual, pred):
    mse = sum(((a - p) * SCALE_DBA) ** 2 for a, p in zip(actual, pred)) / len(actual)
    return math.sqrt(mse)


def main():
    enc = LstmLayer(1, HIDDEN_DIM)
    bottleneck = DenseLayer(HIDDEN_DIM, LATENT_DIM, use_tanh=True)
    dec = LstmLayer(LATENT_DIM, HIDDEN_DIM)
    out_proj = DenseLayer(HIDDEN_DIM, 1, use_tanh=False)

    train_data = [generate_normal_window() for _ in range(160)]
    val_normal = [generate_normal_window() for _ in range(50)]

    epochs = 40
    batch_size = 16
    lr = 0.012
    step_t = 0

    for ep in range(1, epochs + 1):
        random.shuffle(train_data)
        total_loss = 0.0
        for b_start in range(0, len(train_data), batch_size):
            batch = train_data[b_start : b_start + batch_size]
            step_t += 1
            for seq in batch:
                preds, (enc_hs, enc_cache, z, dec_hs, dec_cache) = forward_autoencoder(
                    enc, bottleneck, dec, out_proj, seq
                )
                d_dec_hs = []
                for t in range(SEQ_LEN):
                    diff = preds[t] - seq[t]
                    total_loss += diff * diff / SEQ_LEN
                    dy = [2.0 * diff / SEQ_LEN]
                    dh = out_proj.backward(dec_hs[t], [preds[t]], dy)
                    d_dec_hs.append(dh)

                d_dec_in = dec.backward(d_dec_hs, dec_cache)
                dz = zeros(LATENT_DIM)
                for t in range(SEQ_LEN):
                    for k in range(LATENT_DIM):
                        dz[k] += d_dec_in[t][k]

                d_enc_last = bottleneck.backward(enc_hs[-1], z, dz)
                d_enc_hs = [zeros(HIDDEN_DIM) for _ in range(SEQ_LEN)]
                d_enc_hs[-1] = d_enc_last
                enc.backward(d_enc_hs, enc_cache)

            cur_lr = lr * (0.985 ** (ep - 1))
            enc.adam_step(cur_lr, step_t, len(batch))
            bottleneck.adam_step(cur_lr, step_t, len(batch))
            dec.adam_step(cur_lr, step_t, len(batch))
            out_proj.adam_step(cur_lr, step_t, len(batch))

        if ep in (1, 10, 20, 30, epochs):
            mean_rmse = sum(
                compute_rmse_dba(s, forward_autoencoder(enc, bottleneck, dec, out_proj, s)[0])
                for s in val_normal
            ) / len(val_normal)
            print(f"Epoch {ep:3d}/{epochs} | Train MSE: {total_loss / len(train_data):.5f} | Val Normal RMSE: {mean_rmse:.3f} dBA", flush=True)

    # Kalibrasi threshold dari distribusi RMSE normal (maksimum + margin 15%)
    val_rmses = sorted(
        compute_rmse_dba(s, forward_autoencoder(enc, bottleneck, dec, out_proj, s)[0])
        for s in val_normal
    )
    max_normal_rmse = val_rmses[-1]
    p95_normal_rmse = val_rmses[int(0.95 * len(val_rmses))]
    threshold_dba = round(max(3.2, max_normal_rmse * 1.15), 2)

    print(f"\nNormal RMSE -> P95: {p95_normal_rmse:.3f} dBA | Max: {max_normal_rmse:.3f} dBA | Threshold: {threshold_dba:.2f} dBA")

    # Uji skenario anomali
    test_cases = {
        "Normal stabil (82 ± 1 dBA)": [0.0, 0.08, -0.05, 0.1, -0.04, 0.06, -0.02, 0.05],
        "Normal naik perlahan": [-0.15, -0.10, -0.05, 0.0, 0.04, 0.09, 0.14, 0.18],
        "Point anomaly (+15 dBA spike)": [0.0, 0.05, -0.03, 0.04, -0.02, 0.03, 0.01, 1.50],
        "Point anomaly (sensor drop -30 dBA)": [0.0, 0.04, -0.02, 0.05, -0.01, 0.02, 0.03, -3.0],
        "Collective anomaly (+12 dBA beruntun)": [0.0, 0.02, -0.03, 0.01, 1.2, 1.3, 1.25, 1.35],
    }
    print("\n=== Evaluasi Skenario ===")
    for name, seq in test_cases.items():
        preds, _ = forward_autoencoder(enc, bottleneck, dec, out_proj, seq)
        rmse = compute_rmse_dba(seq, preds)
        status = "ANOMALI" if rmse > threshold_dba else "NORMAL"
        print(f"  {name:40s} -> RMSE={rmse:5.2f} dBA | Pred[-1]={preds[-1]*SCALE_DBA:+.2f} | {status}")

    def round_mat(m):
        return [[round(v, 5) for v in row] for row in m]

    def round_vec(v):
        return [round(x, 5) for x in v]

    out_obj = {
        "model_name": "GeoLeq LSTM Autoencoder (Hammad et al., 2023)",
        "architecture": {
            "seq_len": SEQ_LEN,
            "hidden_dim": HIDDEN_DIM,
            "latent_dim": LATENT_DIM,
            "activation": "tanh",
            "scale_dba": SCALE_DBA,
        },
        "calibration": {
            "rmse_threshold_dba": threshold_dba,
            "val_normal_p95_rmse": round(p95_normal_rmse, 3),
            "val_normal_max_rmse": round(max_normal_rmse, 3),
        },
        "encoder": {
            "Wx": round_mat(enc.Wx),
            "Wh": round_mat(enc.Wh),
            "b": round_vec(enc.b),
        },
        "bottleneck": {
            "W": round_mat(bottleneck.W),
            "b": round_vec(bottleneck.b),
        },
        "decoder": {
            "Wx": round_mat(dec.Wx),
            "Wh": round_mat(dec.Wh),
            "b": round_vec(dec.b),
        },
        "output_proj": {
            "W": round_mat(out_proj.W),
            "b": round_vec(out_proj.b),
        },
    }

    out_path = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        "assets",
        "models",
        "lstm_autoencoder_weights.json",
    )
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(out_obj, f, separators=(",", ":"))

    print(f"\nWeights saved to: {out_path} ({os.path.getsize(out_path):,} bytes)")


if __name__ == "__main__":
    main()
