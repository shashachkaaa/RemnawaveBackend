import { InboundConfig, StreamSettingsConfig } from 'xray-typed';

/**
 * XDRIVE transport (Xray-core v26.9.30+): VLESS traffic is relayed through a
 * remote storage folder (Google Drive, S3, WebDAV/REST services via "template", ...).
 *
 * `xray-typed` does not know this transport yet, so its settings are accessed
 * through these helpers instead of the typed `StreamSettingsConfig`.
 *
 * https://github.com/XTLS/Xray-core/pull/5645
 */
export const XDRIVE_NETWORK = 'xdrive';

export type TXDriveSettings = Record<string, unknown>;

type TStreamSettingsLike = StreamSettingsConfig | Record<string, unknown> | null | undefined;

export function getStreamNetwork(streamSettings: TStreamSettingsLike): string | undefined {
    if (!streamSettings || typeof streamSettings !== 'object') return undefined;

    const { network } = streamSettings as { network?: unknown };

    return typeof network === 'string' ? network : undefined;
}

export function isXDriveStream(streamSettings: TStreamSettingsLike): boolean {
    return getStreamNetwork(streamSettings) === XDRIVE_NETWORK;
}

export function getXDriveSettings(streamSettings: TStreamSettingsLike): TXDriveSettings | null {
    if (!streamSettings || typeof streamSettings !== 'object') return null;

    const settings = (streamSettings as { xdriveSettings?: unknown }).xdriveSettings;

    if (!settings || typeof settings !== 'object' || Array.isArray(settings)) {
        return null;
    }

    return settings as TXDriveSettings;
}

/**
 * Mirrors the checks Xray-core does in `validateXDrive` (infra/conf/xray.go),
 * so a broken profile is rejected by the panel instead of crashing Xray on the node.
 */
export function validateXDriveInbound(inbound: InboundConfig): void {
    if (!isXDriveStream(inbound.streamSettings)) return;

    const tag = inbound.tag;

    if (inbound.protocol !== 'vless') {
        throw new Error(
            `The xdrive transport can only be used by VLESS (inbound "${tag}" uses "${inbound.protocol}").`,
        );
    }

    const settings = (inbound.settings ?? {}) as { decryption?: unknown; flow?: unknown };

    if (
        typeof settings.decryption !== 'string' ||
        settings.decryption === '' ||
        settings.decryption === 'none'
    ) {
        throw new Error(
            `The xdrive transport needs VLESS "decryption" in inbound "${tag}". ` +
                'Generate a key pair with "xray vlessenc" and put the decryption part into inbound → settings → decryption.',
        );
    }

    if (typeof settings.flow === 'string' && settings.flow !== '' && settings.flow !== 'none') {
        throw new Error(
            `The xdrive transport doesn't support VLESS "flow" (inbound "${tag}"). Remove settings → flow.`,
        );
    }

    if (typeof inbound.port === 'string' && /[,-]/.test(inbound.port)) {
        throw new Error(
            `The xdrive transport can only listen on one port (inbound "${tag}" has "${inbound.port}").`,
        );
    }

    const xdriveSettings = getXDriveSettings(inbound.streamSettings);

    if (!xdriveSettings) {
        throw new Error(`Inbound "${tag}" uses the xdrive transport but has no "xdriveSettings".`);
    }

    if (typeof xdriveSettings.service !== 'string' || xdriveSettings.service === '') {
        throw new Error(
            `Inbound "${tag}": xdriveSettings → service is required ` +
                '("google-drive", "s3", "template" or "local").',
        );
    }
}
