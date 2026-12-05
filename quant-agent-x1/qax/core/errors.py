"""Error types shared across QUANT AGENT X1."""


class QaxError(Exception):
    """Base class."""


class ConfigError(QaxError):
    """Invalid or missing configuration."""


class DataError(QaxError):
    """Market data could not be obtained or failed validation."""


class ProviderError(DataError):
    """A data provider returned an error or an unusable response."""


class LockedDataError(QaxError):
    """Code tried to read data outside the period its phase is allowed to see."""
