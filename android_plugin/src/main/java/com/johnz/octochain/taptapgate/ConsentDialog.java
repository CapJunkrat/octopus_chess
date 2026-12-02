package com.johnz.octochain.taptapgate;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.net.Uri;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.method.LinkMovementMethod;
import android.text.style.ClickableSpan;
import android.util.Log;
import android.view.View;
import android.widget.TextView;

import androidx.annotation.NonNull;

/**
 * The privacy consent prompt as a native Android dialog. A Godot-drawn card is pixels on a GL
 * surface, so compliance scanners (TapTap's 合规检测) and accessibility services cannot read its
 * text or find its buttons; a native dialog exposes both, so the moment of consent is visible to
 * them. View only: it reports the answer and decides nothing. Must be called on the UI thread.
 */
final class ConsentDialog {
    private static final String TAG = "TapTapGate";

    interface Answer {
        void onAnswer(boolean agreed);
    }

    private ConsentDialog() {
    }

    /**
     * Shows the dialog. It cannot be dismissed with Back or an outside tap, only with one of the
     * two buttons. The linkText part of message opens policyUrl in the browser without closing it.
     */
    static void show(Activity activity, String title, String message, String linkText, String policyUrl,
                     String agreeText, String declineText, Answer answer) {
        SpannableString text = new SpannableString(message);
        int at = linkText.isEmpty() ? -1 : message.indexOf(linkText);
        if (at >= 0) {
            text.setSpan(new ClickableSpan() {
                @Override
                public void onClick(@NonNull View widget) {
                    try {
                        activity.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(policyUrl)));
                    } catch (Exception e) {
                        Log.w(TAG, "cannot open privacy policy", e);
                    }
                }
            }, at, at + linkText.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        }
        AlertDialog dialog = new AlertDialog.Builder(activity, android.R.style.Theme_DeviceDefault_Light_Dialog_Alert)
                .setTitle(title)
                .setMessage(text)
                .setCancelable(false)
                .setPositiveButton(agreeText, (d, which) -> answer.onAnswer(true))
                .setNegativeButton(declineText, (d, which) -> answer.onAnswer(false))
                .create();
        dialog.setCanceledOnTouchOutside(false);
        dialog.show();
        TextView body = dialog.findViewById(android.R.id.message);
        if (body != null) {
            body.setMovementMethod(LinkMovementMethod.getInstance());  // makes the link tappable
        }
    }
}
