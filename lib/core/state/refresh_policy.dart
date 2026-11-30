/// Returning to a page within this window reuses the data already on screen
/// instead of firing another request. Explicit refreshes always bypass it.
const Duration pageRefreshThrottle = Duration(seconds: 30);
