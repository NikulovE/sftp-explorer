using Windows.ApplicationModel.Resources;
using SftpExplorerWinUI.Services;

namespace SftpExplorerWinUI.Helpers
{
    public static class LocalizationHelper
    {
        private static ResourceLoader? _resourceLoader;

        public static ResourceLoader ResourceLoader
        {
            get
            {
                _resourceLoader ??= new ResourceLoader();
                return _resourceLoader;
            }
        }

        public static string GetString(string key)
        {
            try
            {
                return ResourceLoader.GetString(key);
            }
            catch
            {
                // Не удалось найти локализованную строку - возвращаем ключ
                return key;
            }
        }

        internal static string GetSftpConnectionErrorMessage(Exception? exception, string hostname, int port)
        {
            var key = SftpConnectionFailure.GetMessageKey(exception);
            if (key != null)
            {
                var endpoint = hostname.Contains(':') && !hostname.StartsWith('[')
                    ? $"[{hostname}]:{port}"
                    : $"{hostname}:{port}";
                return string.Format(GetString(key), endpoint);
            }

            return exception?.Message ?? GetString("ConnectionFailedTitle");
        }
    }
}
