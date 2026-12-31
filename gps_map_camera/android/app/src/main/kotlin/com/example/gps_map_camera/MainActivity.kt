package com.example.gps_map_camera

import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val galleryChannel = "com.example.gps_map_camera/gallery"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, galleryChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openGallery" -> result.success(openNativeGallery())
                    "getAlbumPhotos" -> {
                        val albumName = call.argument<String>("albumName") ?: "GPS Map Camera"
                        result.success(queryAlbumPhotos(albumName))
                    }
                    "openPhotoInGallery" -> {
                        val uriString = call.argument<String>("uri")
                        if (uriString.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            result.success(openSinglePhoto(Uri.parse(uriString)))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun queryAlbumPhotos(albumName: String): List<Map<String, Any?>> {
        val photos = mutableListOf<Map<String, Any?>>()
        val targetLower = albumName.trim().lowercase()
        if (targetLower.isEmpty()) return photos

        val collection = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        val projection = mutableListOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.DATE_ADDED,
            MediaStore.Images.Media.DATE_MODIFIED,
            MediaStore.Images.Media.SIZE,
            MediaStore.Images.Media.BUCKET_DISPLAY_NAME,
            @Suppress("DEPRECATION")
            MediaStore.Images.Media.DATA,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.Images.Media.RELATIVE_PATH)
        }

        val sortOrder =
            "${MediaStore.Images.Media.DATE_MODIFIED} DESC, ${MediaStore.Images.Media.DATE_ADDED} DESC, ${MediaStore.Images.Media._ID} DESC"

        runCatching {
            contentResolver.query(
                collection,
                projection.toTypedArray(),
                null,
                null,
                sortOrder
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                val nameCol = cursor.getColumnIndex(MediaStore.Images.Media.DISPLAY_NAME)
                val addedCol = cursor.getColumnIndex(MediaStore.Images.Media.DATE_ADDED)
                val modifiedCol = cursor.getColumnIndex(MediaStore.Images.Media.DATE_MODIFIED)
                val sizeCol = cursor.getColumnIndex(MediaStore.Images.Media.SIZE)
                val bucketCol = cursor.getColumnIndex(MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
                @Suppress("DEPRECATION")
                val dataCol = cursor.getColumnIndex(MediaStore.Images.Media.DATA)
                val relPathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    cursor.getColumnIndex(MediaStore.Images.Media.RELATIVE_PATH)
                } else {
                    -1
                }

                while (cursor.moveToNext()) {
                    val bucket = if (bucketCol >= 0) cursor.getString(bucketCol) ?: "" else ""
                    val dataPath = if (dataCol >= 0) cursor.getString(dataCol) ?: "" else ""
                    val relPath = if (relPathCol >= 0) cursor.getString(relPathCol) ?: "" else ""

                    val matchesBucket = bucket.trim().lowercase() == targetLower
                    val matchesPath = relPath.lowercase().contains("/$targetLower/") ||
                        relPath.lowercase().startsWith("$targetLower/") ||
                        dataPath.lowercase().contains("/$targetLower/")

                    if (!matchesBucket && !matchesPath) continue

                    val id = cursor.getLong(idCol)
                    val contentUri = ContentUris.withAppendedId(collection, id).toString()
                    val name = if (nameCol >= 0) cursor.getString(nameCol) ?: "" else ""
                    val dateAdded = if (addedCol >= 0) cursor.getLong(addedCol) else 0L
                    val dateModified = if (modifiedCol >= 0) cursor.getLong(modifiedCol) else 0L
                    val size = if (sizeCol >= 0) cursor.getLong(sizeCol) else 0L

                    photos.add(
                        mapOf(
                            "id" to id,
                            "uri" to contentUri,
                            "path" to dataPath,
                            "name" to name,
                            "timestamp" to maxOf(dateModified, dateAdded),
                            "size" to size,
                        )
                    )
                }
            }
        }

        return photos
    }

    private fun openSinglePhoto(uri: Uri): Boolean {
        val pm = packageManager
        val excludedPackages = setOf("com.google.android.apps.photos")
        val viewIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "image/*")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        if (launchFirstMatching(pm, viewIntent, excludedPackages)) {
            return true
        }
        return runCatching {
            viewIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(viewIntent)
            true
        }.getOrDefault(false)
    }

    private fun openNativeGallery(): Boolean {
        val pm = packageManager
        val excludedPackages = setOf("com.google.android.apps.photos")

        // 1. Prefer the device's default Gallery app (excluding Google Photos).
        val appGalleryIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_APP_GALLERY)
        }
        if (launchFirstMatching(pm, appGalleryIntent, excludedPackages)) {
            return true
        }

        // 2. Check viewers for MediaStore images (excluding Google Photos).
        val mediaViewIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                MediaStore.Images.Media.CONTENT_TYPE
            )
        }
        if (launchFirstMatching(pm, mediaViewIntent, excludedPackages)) {
            return true
        }

        // 3. Fallback to well-known OEM / built-in gallery package names.
        val knownGalleryPackages = listOf(
            "com.vivo.gallery",
            "com.sec.android.gallery3d",
            "com.miui.gallery",
            "com.coloros.gallery3d",
            "com.oppo.gallery3d",
            "com.oplus.gallery",
            "com.oneplus.gallery",
            "com.huawei.photos",
            "com.asus.gallery",
            "com.motorola.MotGallery2",
            "com.android.gallery3d",
            "org.fossify.gallery",
            "com.simplemobiletools.gallery.pro",
            "com.simplemobiletools.gallery",
        )
        for (pkg in knownGalleryPackages) {
            val launchIntent = pm.getLaunchIntentForPackage(pkg)
            if (launchIntent != null) {
                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                return runCatching {
                    startActivity(launchIntent)
                    true
                }.getOrDefault(false)
            }
        }

        return false
    }

    private fun launchFirstMatching(
        pm: PackageManager,
        baseIntent: Intent,
        excludedPackages: Set<String>
    ): Boolean {
        val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(
                baseIntent,
                PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(baseIntent, PackageManager.MATCH_DEFAULT_ONLY)
        }

        val target = resolved.firstOrNull { info ->
            info.activityInfo.packageName !in excludedPackages
        } ?: return false

        val explicitIntent = Intent(baseIntent).apply {
            setClassName(target.activityInfo.packageName, target.activityInfo.name)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (baseIntent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0) {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        return runCatching {
            startActivity(explicitIntent)
            true
        }.getOrDefault(false)
    }
}
