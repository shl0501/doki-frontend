"""두 손 손짓 분류기 (MediaPipe 판): MediaPipe 손 관절 21점 x 2 -> 하트 · 합장 · 타임아웃 · X · 네모 틀 · 없음.

    VISION_POC=~/ondevice-observation-handoff/tools/vision-poc \\
      $VISION_POC/.venv/bin/python pair_train.py [--write ../src/main/assets/hand_pair_v1.json]

입력은 iOS 학습 도구 hand_pair_train.py 의 pair_features 와 같다(110개) — 앱(Kotlin HandPairClassifier)도 같은 계산.
자료: $VISION_POC/eval-data/hagrid2/mediapipe-hands.jsonl (HaGRID v2 공개 사진에서 뽑은 MediaPipe 좌표).
iOS 모델(Apple 관절로 학습)을 MediaPipe 관절에 그대로 쓴 결과도 함께 낸다.
"""
import json, os, sys
from pathlib import Path
import numpy as np
from sklearn.model_selection import GroupKFold
from sklearn.neural_network import MLPClassifier
from sklearn.preprocessing import StandardScaler

POC = Path(os.environ.get("VISION_POC", Path.home() / "ondevice-observation-handoff/tools/vision-poc"))
sys.path.insert(0, str(POC))
from hand_pair_train import MAP, KO, THRESHOLD, MAX_WRIST, pair_features  # noqa: E402


def load():
    rows = []
    for line in open(POC / "eval-data/hagrid2/mediapipe-hands.jsonl"):
        v = json.loads(line)
        w, h = v["size"]
        cls = v["file"].split("/")[0]
        label = MAP.get(cls, "none")
        # HaGRID 정답 상자 중 MediaPipe 가 손을 찾은 것만(찾지 못한 것은 상자만 있다)
        hands = [x for x in v["hands"] if "points" in x]
        if label != "none":
            hands = [x for x in hands if x.get("label") == cls] or hands
        if len(hands) < 2:
            continue
        px = [[(p[0] * w, p[1] * h) for p in hd["points"]] for hd in hands[:2]]
        feats = []
        for flip in (False, True):
            q = [[(w - t[0], t[1]) for t in hd] for hd in px] if flip else px
            feats.append(pair_features(q[0], q[1]))
        if feats[0] is None:
            continue
        rows.append({"label": label, "user": v.get("user") or v["file"], "x": feats[0], "xf": feats[1]})
    return rows


def ios_predict(X):
    m = json.loads((POC / "hand_pair_model.json").read_text())
    z = (X - np.array(m["mean"])) / np.array(m["std"])
    for k, L in enumerate(m["layers"]):
        z = z @ np.array(L["w"]).T + np.array(L["b"])
        if k < len(m["layers"]) - 1:
            z = np.maximum(z, 0)
    e = np.exp(z - z.max(1, keepdims=True))
    return m["classes"], e / e.sum(1, keepdims=True)


def report(name, y, pred, classes):
    rec = np.mean([np.mean(pred[y == k] == k) for k in classes if k != "none"])
    print(f"\n{name}: 손짓 평균 맞힘 {rec * 100:.1f}%")
    print("| 두 손 손짓 | 사진 | 맞힘 | 다른 사진에서 헛짚음 |")
    for c in classes:
        if c == "none":
            continue
        print(f"| {KO[c]} | {(y == c).sum()} | {np.mean(pred[y == c] == c) * 100:.0f}% | {np.mean(pred[y != c] == c) * 100:.1f}% |")
    n = y == "none"
    print(f"| (없음인데 뭔가 말함) | {n.sum()} | {np.mean(pred[n] != '') * 100:.1f}% | |")


def decide(proba, classes, near):
    top = proba.argmax(1)
    return np.array([classes[t] if proba[i, t] >= THRESHOLD and classes[t] != "none" and near[i] else "" for i, t in enumerate(top)])


def main():
    rows = load()
    classes = [c for c in KO if any(r["label"] == c for r in rows)]
    X = np.array([r["x"] for r in rows]); Xf = np.array([r["xf"] for r in rows])
    y = np.array([r["label"] for r in rows]); g = np.array([r["user"] for r in rows])
    near = X[:, -1] <= MAX_WRIST
    print({KO[c]: int((y == c).sum()) for c in classes})
    ic, ip = ios_predict(X)
    report("iOS 모델을 MediaPipe 관절에 그대로", y, decide(ip, ic, near), classes)
    build = lambda: MLPClassifier((64,), alpha=1e-2, max_iter=1500, random_state=0)
    proba = np.zeros((len(rows), len(classes)))
    for tr, te in GroupKFold(5).split(X, y, g):
        sc = StandardScaler().fit(np.vstack([X[tr], Xf[tr]]))
        m = build().fit(sc.transform(np.vstack([X[tr], Xf[tr]])), np.concatenate([y[tr], y[tr]]))
        proba[np.ix_(te, [classes.index(c) for c in m.classes_])] = m.predict_proba(sc.transform(X[te]))
    report("MediaPipe 관절로 새로 학습 (사람 단위 5겹 교차 검증)", y, decide(proba, classes, near), classes)
    if "--write" in sys.argv:
        path = Path(sys.argv[sys.argv.index("--write") + 1])
        A = np.vstack([X, Xf]); sc = StandardScaler().fit(A)
        m = build().fit(sc.transform(A), np.concatenate([y, y]))
        out = {"classes": [str(c) for c in m.classes_], "threshold": THRESHOLD, "max_wrist": MAX_WRIST,
               "mean": sc.mean_.round(6).tolist(), "std": sc.scale_.round(6).tolist(),
               "input": "MediaPipe Hand Landmarker 21 points x 2 -> pair_features 110",
               "note": "Experimental. HaGRID v2 public photos.",
               "layers": [{"w": W.T.round(5).tolist(), "b": b.round(5).tolist()} for W, b in zip(m.coefs_, m.intercepts_)]}
        path.write_text(json.dumps(out))
        print(f"\n{path.name} {path.stat().st_size / 1024:.0f}KB · {out['classes']}")


if __name__ == "__main__":
    main()

