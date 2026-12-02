package com.johnz.octochain.taptapgate;

import androidx.annotation.NonNull;

import com.taptap.sdk.core.TapTapSdkBaseOptions;

/**
 * Extra TapSDK init option that turns off TapSDK's OAID lookup (MSA / vendor reflection in
 * com.taptap.sdk.common.oaid). The game never needs OAID.
 *
 * TapTapSdk.init(context, options, BaseOptions...) passes each extra option on as its
 * toString() JSON; OptionsAdapter reads the key "disableReflectionOAID" and
 * TapTapSdkInitializer.initialize() skips OAIDManager when it is true (checked with javap on
 * TapSDK 4.11.1). 4.11.1 already defaults to true on this path; this makes it explicit, so an
 * SDK upgrade that changes the default cannot quietly start reading OAID.
 */
final class OaidOffOptions implements TapTapSdkBaseOptions {
    @NonNull
    @Override
    public String toString() {
        return "{\"disableReflectionOAID\":true}";
    }
}
