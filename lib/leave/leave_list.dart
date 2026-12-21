import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:bal_kalyan_school/leave/leave_apply.dart';
import 'package:flutter/material.dart';
import 'package:bal_kalyan_school/api_service.dart';
import 'package:url_launcher/url_launcher.dart';

class LeaveListPage extends StatefulWidget {
  const LeaveListPage({super.key});

  @override
  State<LeaveListPage> createState() => _LeaveListPageState();
}

class _LeaveListPageState extends State<LeaveListPage> {
  List<dynamic> leaves = [];
  bool isLoading = true;
  bool _isDownloading = false;

  @override
  void initState() {
    super.initState();
    fetchLeaves();
  }

  Future<void> fetchLeaves() async {
    setState(() => isLoading = true);

    final response = await ApiService.post(context, "/student/leave");

    if (response != null && response.statusCode == 200) {
      final data = jsonDecode(response.body);

      setState(() {
        leaves = data;
        isLoading = false;
      });
    } else {
      setState(() => isLoading = false);
      debugPrint("❌ Failed to load leave list");
    }
  }

  Color getStatusColor(dynamic status) {
    final text = getStatusText(status);

    switch (text.toLowerCase()) {
      case "approved":
        return Colors.green;
      case "pending":
        return Colors.orange;
      case "rejected":
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Future<void> downloadFile(String attachment) async {
    if (_isDownloading || attachment.trim().isEmpty) return;

    setState(() => _isDownloading = true);

    try {
      final url = ApiService.getFullUrl(attachment.trim());

      debugPrint("DOWNLOAD URL: $url");

      final response = await http.get(Uri.parse(url));

      debugPrint("STATUS: ${response.statusCode}");
      debugPrint("CONTENT TYPE: ${response.headers['content-type']}");
      debugPrint("FILE SIZE: ${response.bodyBytes.length}");

      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw Exception("File download failed");
      }

      if ((response.headers['content-type'] ?? '').toLowerCase().contains(
        'text/html',
      )) {
        throw Exception("Invalid file response");
      }

      String fileName = Uri.parse(url).pathSegments.isNotEmpty
          ? Uri.decodeComponent(Uri.parse(url).pathSegments.last)
          : "Leave_Attachment.pdf";

      fileName = fileName.replaceAll(RegExp(r'[^\w\-.]'), '_');

      final directory = await getApplicationDocumentsDirectory();

      final file = File('${directory.path}/$fileName');

      await file.writeAsBytes(response.bodyBytes, flush: true);

      if (!mounted) return;

      // Download complete, now open file directly
      final result = await OpenFile.open(file.path);

      debugPrint("OPEN FILE RESULT: ${result.message}");

      if (result.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("File saved, but could not open: ${result.message}"),
          ),
        );
      }
    } catch (e) {
      debugPrint("DOWNLOAD ERROR: $e");

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Download failed: $e")));
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  Future<void> openAttachment(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      debugPrint("❌ Cannot open file");
    }
  }

  String getStatusText(dynamic status) {
    /// 🔹 Handle numeric values

    if (status == 1 || status == "1") return "Approved";
    if (status == 0 || status == "0") return "Pending";

    final s = status.toString().toLowerCase();

    if (s == "approved") return "Approved";
    if (s == "rejected") return "Rejected";
    if (s == "pending") return "Pending";

    /// 🔹 Default case
    return "Pending";
  }

  Widget buildLeaveCard(Map<String, dynamic> leave) {
    final statusText = getStatusText(leave["Status"]);
    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// 🔹 Purpose (Top)
            Text(
              leave["Purpose"] ?? "",
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 6),

            /// 🔹 Row 1 → Start & End Date
            Row(
              children: [
                /// 🔹 Left → Start Date
                const Icon(Icons.calendar_month, size: 14),
                const SizedBox(width: 4),
                Text(leave["StartDate"], style: const TextStyle(fontSize: 12)),

                const SizedBox(width: 6),
                const Icon(Icons.arrow_forward, size: 14),
                const SizedBox(width: 6),

                /// 🔹 End Date
                Text(leave["EndDate"], style: const TextStyle(fontSize: 12)),

                /// 🔹 Spacer → push attachment right
                const Spacer(),

                /// Attachment (ONLY if exists)
                if (leave["Attachment"] != null &&
                    leave["Attachment"].toString().isNotEmpty) ...[
                  const SizedBox(height: 8),

                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // View Button
                      InkWell(
                        onTap: () => openAttachment(leave["Attachment"]),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.visibility_rounded,
                                size: 12,
                                color: Color(0xFF1479F6),
                              ),
                              SizedBox(width: 3),
                              Text(
                                'View',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1479F6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(width: 5),

                      // Download Button
                      InkWell(
                        onTap: () async {
                          await downloadFile(leave["Attachment"].toString());
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F8F0),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.download_rounded,
                                size: 12,
                                color: Color(0xFF159968),
                              ),
                              SizedBox(width: 3),
                              Text(
                                'Download',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF159968),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),

            /// 🔹 Row 2 → Days | Applied | Status
            Row(
              children: [
                /// Days
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.timelapse, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        "${leave["LeaveDays"]} days",
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),

                /// Applied Date
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.edit_calendar, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        leave["ApplyDate"],
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),

                /// Status
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: getStatusColor(statusText).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: getStatusColor(statusText),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Leaves'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),

      /// ✅ FAB ADDED HERE
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,

      floatingActionButton: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10, right: 4),
          child: FloatingActionButton.extended(
            backgroundColor: AppColors.primary,
            icon: const Icon(Icons.add),
            label: const Text("Apply"),
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ApplyLeavePage()),
              );

              if (result == true) {
                fetchLeaves();
              }
            },
          ),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : leaves.isEmpty
          ? const Center(child: Text("No leave records found"))
          : RefreshIndicator(
              onRefresh: fetchLeaves,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 80),
                itemCount: leaves.length,
                itemBuilder: (context, index) {
                  return buildLeaveCard(leaves[index]);
                },
              ),
            ),
    );
  }
}
