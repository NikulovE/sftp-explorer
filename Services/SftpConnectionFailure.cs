using System.Net.Sockets;
using Renci.SshNet.Common;
using Renci.SshNet.Messages.Transport;

namespace SftpExplorerWinUI.Services;

internal static class SftpConnectionFailure
{
    public static string? GetHostnameErrorKey(string hostname)
    {
        var trimmed = hostname.Trim();
        var separator = trimmed.IndexOf("://", StringComparison.Ordinal);
        if (separator <= 0 || !Uri.CheckSchemeName(trimmed[..separator]))
        {
            return null;
        }

        return trimmed[..separator].Equals("sftp", StringComparison.OrdinalIgnoreCase)
            ? "SftpConnectionHostnameOnly"
            : "SftpConnectionUnsupportedProtocol";
    }

    public static string? GetMessageKey(Exception? exception) => exception switch
    {
        InvalidSftpHostnameException invalidHostname => invalidHostname.MessageKey,
        SshAuthenticationException => "SftpConnectionAuthenticationFailed",
        SshOperationTimeoutException or TimeoutException => "SftpConnectionTimedOut",
        SocketException { SocketErrorCode: SocketError.HostNotFound or SocketError.NoData or SocketError.TryAgain }
            => "SftpConnectionHostNotFound",
        SocketException { SocketErrorCode: SocketError.TimedOut } => "SftpConnectionTimedOut",
        SocketException { SocketErrorCode: SocketError.ConnectionReset or SocketError.ConnectionAborted }
            => "SftpConnectionClosed",
        SocketException => "SftpConnectionUnreachable",
        SshConnectionException { DisconnectReason: DisconnectReason.ConnectionLost } => "SftpConnectionClosed",
        SshConnectionException
        {
            DisconnectReason: DisconnectReason.ProtocolError or DisconnectReason.ProtocolVersionNotSupported
                or DisconnectReason.KeyExchangeFailed
        } => "SftpConnectionIncompatibleServer",
        // SSH.NET reports the rejected subsystem request as an untyped SshException.
        SshException { Message: "Subsystem 'sftp' could not be executed." } => "SftpConnectionSubsystemUnavailable",
        NotSupportedException ex when ex.Message.StartsWith("Server SFTP version ", StringComparison.Ordinal)
            => "SftpConnectionIncompatibleServer",
        _ => null
    };
}

internal sealed class InvalidSftpHostnameException(string messageKey)
    : ArgumentException("The SFTP connection requires a hostname or IP address without a URL scheme.")
{
    public string MessageKey { get; } = messageKey;
}
