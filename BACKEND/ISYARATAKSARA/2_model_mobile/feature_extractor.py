"""Hybrid hand ROI image and MediaPipe landmark feature extraction."""
from __future__ import annotations

import cv2
import numpy as np
from skimage.feature import graycomatrix, graycoprops

IMAGE_FEATURES = ["intensity_mean", "intensity_std", "intensity_min", "intensity_max",
                  "mean_r", "mean_g", "mean_b", "edge_density",
                  "contrast", "homogeneity", "energy", "correlation",
                  "area", "perimeter", "aspect_ratio", "extent", "solidity", "circularity"]
LANDMARK_NAMES = [f"hand{hand}_{joint}_{axis}" for hand in (1, 2)
                  for joint in ("wrist", "thumb_cmc", "thumb_mcp", "thumb_ip", "thumb_tip",
                                "index_mcp", "index_pip", "index_dip", "index_tip", "middle_mcp",
                                "middle_pip", "middle_dip", "middle_tip", "ring_mcp", "ring_pip",
                                "ring_dip", "ring_tip", "pinky_mcp", "pinky_pip", "pinky_dip", "pinky_tip")
                  for axis in "xyz"]


def get_feature_names():
    return LANDMARK_NAMES + IMAGE_FEATURES


def locate_roi(image_bgr, landmarks=None, padding=0.25):
    """Crop around first-hand normalized landmarks (one per crop)."""
    h, w = image_bgr.shape[:2]
    if landmarks is not None:
        landmarks = getattr(landmarks, "landmark", landmarks)
        pts = np.array([[p.x * w, p.y * h] if hasattr(p, "x") else [p[0] * w, p[1] * h]
                        for p in landmarks], dtype=np.float32)
        x1, y1 = pts.min(axis=0); x2, y2 = pts.max(axis=0)
        px, py = max((x2-x1)*padding, 8), max((y2-y1)*padding, 8)
        x1, y1 = max(0, int(x1-px)), max(0, int(y1-py))
        x2, y2 = min(w, int(x2+px)), min(h, int(y2+py))
        if x2 > x1 and y2 > y1:
            return image_bgr[y1:y2, x1:x2]
    return image_bgr


def _skin_contour(roi):
    ycrcb = cv2.cvtColor(roi, cv2.COLOR_BGR2YCrCb)
    mask = cv2.inRange(ycrcb, np.array([0, 133, 77]), np.array([255, 180, 135]))
    kernel = np.ones((5, 5), np.uint8)
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, kernel)
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel)
    contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    return mask, max(contours, key=cv2.contourArea) if contours else None


def extract_image_features(image_bgr, landmarks=None, return_visuals=False):
    roi = cv2.resize(locate_roi(image_bgr, landmarks), (128, 128), interpolation=cv2.INTER_AREA)
    gray = cv2.cvtColor(roi, cv2.COLOR_BGR2GRAY)
    rgb = cv2.cvtColor(roi, cv2.COLOR_BGR2RGB)
    edges = cv2.Canny(gray, 100, 200)
    mask, contour = _skin_contour(roi)
    quantized = (gray // 16).astype(np.uint8)
    glcm = graycomatrix(quantized, [1], [0, np.pi/4, np.pi/2, 3*np.pi/4],
                        levels=16, symmetric=True, normed=True)
    texture = [float(np.mean(graycoprops(glcm, prop))) for prop in
               ("contrast", "homogeneity", "energy", "correlation")]
    shape = [0.0] * 6
    if contour is not None:
        area, perimeter = cv2.contourArea(contour), cv2.arcLength(contour, True)
        x, y, w, h = cv2.boundingRect(contour)
        hull_area = cv2.contourArea(cv2.convexHull(contour))
        shape = [area, perimeter, w/max(h, 1), area/max(w*h, 1),
                 area/max(hull_area, 1e-9), 4*np.pi*area/max(perimeter**2, 1e-9)]
    values = [float(gray.mean()), float(gray.std()), float(gray.min()), float(gray.max()),
              *map(float, rgb.mean(axis=(0, 1))), float(np.count_nonzero(edges)/edges.size),
              *texture, *shape]
    if return_visuals:
        overlay = roi.copy()
        if contour is not None:
            cv2.drawContours(overlay, [contour], -1, (0, 255, 0), 2)
        return values, {"roi": roi, "grayscale": gray, "contour": overlay, "canny": edges}
    return values


def extract_feature_vector(image_bgr, hands=(), return_visuals=False):
    """Image descriptors plus two sorted wrist-relative, scale-normalized hands."""
    vectors = []
    for hand in hands[:2]:
        hand = getattr(hand, "landmark", hand)
        lm = np.asarray([[p.x, p.y, p.z] if hasattr(p, "x") else p for p in hand], dtype=np.float32)
        vectors.append(lm)
    vectors.sort(key=lambda v: v[0, 0])
    roi_landmarks = getattr(hands[0], "landmark", hands[0]) if hands else None
    if return_visuals:
        image_values, visuals = extract_image_features(image_bgr, roi_landmarks, True)
    else:
        image_values = extract_image_features(image_bgr, roi_landmarks)
    landmarks = np.zeros(126, dtype=np.float32)
    for i, lm in enumerate(vectors):
        rel = lm - lm[0]
        scale = max(float(np.linalg.norm(rel, axis=1).max()), 1e-6)
        landmarks[i*63:(i+1)*63] = (rel/scale).flatten()
    vector = np.asarray(landmarks.tolist() + image_values, dtype=np.float32)
    return (vector, visuals) if return_visuals else vector
