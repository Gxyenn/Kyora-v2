package com.kyora.app

import android.annotation.SuppressLint
import android.app.Activity
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout

/** Pemutar embed film. Pindah halaman ke situs lain (iklan) diblokir. */
class FilmPlayerActivity : Activity() {
    private lateinit var web: WebView
    private lateinit var root: FrameLayout
    private var layarPenuh: View? = null
    private var tutupLayarPenuh: WebChromeClient.CustomViewCallback? = null

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        title = intent.getStringExtra("judul")
        val url = intent.getStringExtra("url") ?: return finish()
        root = FrameLayout(this)
        web = WebView(this)
        root.addView(web)
        setContentView(root)
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.settings.mediaPlaybackRequiresUserGesture = false
        web.settings.setSupportMultipleWindows(false)
        web.settings.allowFileAccess = false
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                request.isForMainFrame && request.url.host != android.net.Uri.parse(url).host
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onShowCustomView(view: View, callback: CustomViewCallback) {
                layarPenuh = view
                tutupLayarPenuh = callback
                root.addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            }

            override fun onHideCustomView() {
                layarPenuh?.let { root.removeView(it) }
                layarPenuh = null
            }
        }
        val referer = intent.getStringExtra("referer").orEmpty()
        web.loadUrl(url, if (referer.isEmpty()) emptyMap() else mapOf("Referer" to referer))
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (layarPenuh != null) tutupLayarPenuh?.onCustomViewHidden() else finish()
    }

    override fun onPause() {
        super.onPause()
        if (::web.isInitialized) web.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (::web.isInitialized) web.onResume()
    }

    override fun onDestroy() {
        if (::web.isInitialized) {
            root.removeView(web)
            web.destroy()
        }
        super.onDestroy()
    }
}
