@file:OptIn(ExperimentalMaterial3Api::class)

package com.rodrigoandreaza.smashot.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rodrigoandreaza.smashot.R
import com.rodrigoandreaza.smashot.core.PhotoRecord
import com.rodrigoandreaza.smashot.store.PhotoStore

@Composable
fun GalleryScreen(store: PhotoStore, onClose: () -> Unit, onOpen: (List<PhotoRecord>, String) -> Unit) {
    var showAll by remember { mutableStateOf(false) }
    var selecting by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf(setOf<String>()) }
    var confirmDelete by remember { mutableStateOf(false) }
    var confirmDeleteSelected by remember { mutableStateOf(false) }
    val items = store.ranked(showAll)

    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text("${items.size}") },
                    navigationIcon = {
                        IconButton(onClick = onClose) { Icon(Icons.Filled.Close, stringResource(R.string.close)) }
                    },
                    actions = {
                        if (selecting) {
                            val all = selected.size == items.size && items.isNotEmpty()
                            TextButton(onClick = { selected = if (all) emptySet() else items.map { it.id }.toSet() }) {
                                Text(stringResource(if (all) R.string.deselect else R.string.select_all))
                            }
                            TextButton(onClick = { selecting = false; selected = emptySet() }) {
                                Text(stringResource(R.string.ok), fontWeight = FontWeight.Bold)
                            }
                        } else {
                            FilterChip(selected = showAll, onClick = { showAll = !showAll }, label = { Text(stringResource(R.string.bursts)) })
                            TextButton(onClick = { selecting = true }) { Text(stringResource(R.string.select)) }
                            IconButton(onClick = { confirmDelete = true }) { Icon(Icons.Filled.Delete, stringResource(R.string.delete_all)) }
                        }
                    },
                )
            },
            bottomBar = {
                if (selecting) {
                    Row(
                        Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            if (selected.isEmpty()) stringResource(R.string.tap_to_select)
                            else stringResource(R.string.n_selected, selected.size)
                        )
                        Spacer(Modifier.weight(1f))
                        Button(
                            onClick = { confirmDeleteSelected = true },
                            enabled = selected.isNotEmpty(),
                            colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFD32F2F), contentColor = Color.White),
                        ) {
                            Icon(Icons.Filled.Delete, null)
                            Text(" " + stringResource(R.string.delete))
                        }
                    }
                }
            },
        ) { pad ->
            if (items.isEmpty()) {
                Column(
                    Modifier.fillMaxSize().padding(pad).padding(32.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Icon(Icons.Filled.PhotoCamera, null, Modifier.padding(8.dp), tint = Color.Gray)
                    Text(stringResource(R.string.no_photos), style = MaterialTheme.typography.titleMedium)
                    Text(stringResource(R.string.no_photos_hint), color = Color.Gray)
                }
            } else {
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(170.dp),
                    contentPadding = PaddingValues(6.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.padding(pad),
                ) {
                    items(items, key = { it.id }) { r ->
                        val isSel = r.id in selected
                        Box(
                            Modifier.clickable {
                                if (selecting) selected = if (isSel) selected - r.id else selected + r.id
                                else onOpen(items, r.id)
                            }
                        ) {
                            ThumbCell(store, r)
                            if (selecting) {
                                Icon(
                                    if (isSel) Icons.Filled.CheckCircle else Icons.Outlined.Circle, null,
                                    tint = if (isSel) Color(0xFF2196F3) else Color.White,
                                    modifier = Modifier.align(Alignment.TopEnd).padding(6.dp),
                                )
                                if (isSel) Box(Modifier.matchParentSize().border(3.dp, Color(0xFF2196F3)))
                            }
                        }
                    }
                }
            }
        }
    }

    if (confirmDeleteSelected) {
        AlertDialog(
            onDismissRequest = { confirmDeleteSelected = false },
            title = { Text(stringResource(R.string.delete_selected_title, selected.size)) },
            text = { Text(stringResource(R.string.delete_selected_msg)) },
            confirmButton = {
                TextButton(onClick = {
                    store.deleteSelected(selected)
                    selected = emptySet()
                    selecting = false
                    confirmDeleteSelected = false
                }) { Text(stringResource(R.string.delete), color = Color(0xFFEF5350)) }
            },
            dismissButton = { TextButton(onClick = { confirmDeleteSelected = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.delete_all_title)) },
            text = { Text(stringResource(R.string.delete_all_msg)) },
            confirmButton = {
                TextButton(onClick = { store.deleteAll(); confirmDelete = false }) {
                    Text(stringResource(R.string.delete_all), color = Color(0xFFEF5350))
                }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun ThumbCell(store: PhotoStore, r: PhotoRecord) {
    val bmp by rememberBitmap(store.fileFor(r), 400)
    Box(Modifier.fillMaxWidth().aspectRatio(4f / 3f).background(Color.Gray.copy(alpha = 0.2f))) {
        bmp?.let {
            Image(it.asImageBitmap(), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
        Text(
            (if (r.favorite) "★ " else "") + "${(r.score * 100).toInt()} · ${r.category.label()}",
            color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.align(Alignment.BottomStart).background(Color.Black.copy(alpha = 0.6f)).padding(4.dp),
        )
    }
}
