package io.nekohasekai.sagernet.ui

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.util.AttributeSet
import android.view.View
import kotlin.math.sin
import kotlin.random.Random

/** Lightweight global snowfall overlay (Christmas touch, 1.1.0.26). */
class SnowfallView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null
) : View(context, attrs) {

    private data class Flake(
        var x: Float, var y: Float, val radius: Float,
        val speed: Float, val sway: Float, val phase: Float, val alpha: Int
    )

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.FILL
    }
    private val flakes = mutableListOf<Flake>()
    private var lastFrameNs = 0L

    init {
        isClickable = false
        isFocusable = false
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (w == 0 || h == 0) return
        if (flakes.isEmpty()) {
            val density = resources.displayMetrics.density
            repeat(70) {
                flakes += Flake(
                    x = Random.nextFloat() * w,
                    y = Random.nextFloat() * h,
                    radius = (1.2f + Random.nextFloat() * 2.6f) * density,
                    speed = (28f + Random.nextFloat() * 55f) * density,
                    sway = (8f + Random.nextFloat() * 22f) * density,
                    phase = Random.nextFloat() * 6.283f,
                    alpha = 90 + Random.nextInt(140)
                )
            }
        }
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (width == 0 || height == 0) return
        val now = System.nanoTime()
        val dt = if (lastFrameNs == 0L) 0.016f
            else ((now - lastFrameNs) / 1_000_000_000f).coerceIn(0f, 0.05f)
        lastFrameNs = now
        val t = now / 1_000_000_000f
        for (f in flakes) {
            f.y += f.speed * dt
            if (f.y - f.radius > height) {
                f.y = -f.radius
                f.x = Random.nextFloat() * width
            }
            val drawX = f.x + sin(t * 0.9f + f.phase) * f.sway * 0.35f
            paint.alpha = f.alpha
            canvas.drawCircle(drawX, f.y, f.radius, paint)
        }
        // 🎅 Santa sleigh with reindeer crossing the top periodically
        val cycle = 18f
        val progress = (t % cycle) / cycle
        if (progress < 0.45f) {
            val density = resources.displayMetrics.density
            val sleighPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 30f * density
            }
            val text = "🦌🦌🛷🎅"
            val textWidth = sleighPaint.measureText(text)
            val sx = width + textWidth - (width + textWidth * 2) * (progress / 0.45f)
            val sy = 64f * density + sin(t * 2.2f) * 6f * density
            canvas.drawText(text, sx, sy, sleighPaint)
        }
        postInvalidateOnAnimation()
    }
}
