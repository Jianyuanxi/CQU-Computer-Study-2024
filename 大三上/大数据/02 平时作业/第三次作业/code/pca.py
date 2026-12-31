"""只用 NumPy 实现的 PCA，接口与 scikit-learn 一致：fit / transform / inverse_transform。"""
import numpy as np


class PCA:
    def __init__(self, n_components=None, standardize=False):
        self.n_components = n_components
        self.standardize = standardize

    def fit(self, X):
        X = np.asarray(X, dtype=float)
        n, p = X.shape
        self.mean_ = X.mean(axis=0)
        self.scale_ = X.std(axis=0, ddof=1) if self.standardize else np.ones(p)
        Z = (X - self.mean_) / self.scale_
        C = Z.T @ Z / (n - 1)                       # 协方差矩阵（标准化后即相关矩阵）
        eigvals, eigvecs = np.linalg.eigh(C)        # 对称矩阵用 eigh，结果升序
        order = np.argsort(eigvals)[::-1]
        # n<p 时多余的特征值理论上为 0，数值上可能是 -1e-12 量级，截断为 0
        eigvals, eigvecs = np.clip(eigvals[order], 0, None), eigvecs[:, order]
        # 符号约定：每个特征向量中绝对值最大的分量取正，便于与 sklearn 对比
        signs = np.sign(eigvecs[np.argmax(np.abs(eigvecs), axis=0), range(p)])
        eigvecs = eigvecs * signs
        k = self.n_components or p
        self.explained_variance_all_ = eigvals
        self.explained_variance_ = eigvals[:k]
        self.explained_variance_ratio_ = eigvals[:k] / eigvals.sum()
        self.components_ = eigvecs[:, :k].T          # k×p，每行一个主成分方向
        self.loadings_ = eigvecs[:, :k] * np.sqrt(eigvals[:k])  # 载荷 p×k
        return self

    def transform(self, X):
        Z = (np.asarray(X, dtype=float) - self.mean_) / self.scale_
        return Z @ self.components_.T

    def fit_transform(self, X):
        return self.fit(X).transform(X)

    def inverse_transform(self, T):
        return (T @ self.components_) * self.scale_ + self.mean_
