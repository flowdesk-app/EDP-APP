const express = require('express');
const router = express.Router();
const { spawn } = require('child_process');
const path = require('path');
const Attendance = require('../models/Attendance');
const Payroll = require('../models/Payroll');
const User = require('../models/User');

const getTodayDateStr = () => {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Kolkata' }).format(new Date());
};

// Exclusive Diamond Products Factory Geofence Settings
const EDP_FACTORY_LATITUDE = 13.03219597771693;
const EDP_FACTORY_LONGITUDE = 80.15540014389221;
const EDP_FACTORY_RADIUS_METERS = 350.0; // 350m buffer for indoor laptop Wi-Fi/IP location

function calculateDistanceMeters(lat1, lon1, lat2, lon2) {
  const R = 6371000; // meters
  const toRad = (x) => (x * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

function verifyEdpGeofence(latitude, longitude) {
  if (latitude === undefined || latitude === null || longitude === undefined || longitude === null) {
    return {
      allowed: false,
      reason: 'Location access required. Please allow browser location permissions to verify terminal presence at Exclusive Diamond Products factory.',
    };
  }
  const lat = Number(latitude);
  const lon = Number(longitude);
  if (isNaN(lat) || isNaN(lon)) {
    return {
      allowed: false,
      reason: 'Invalid GPS coordinates received.',
    };
  }
  const distance = calculateDistanceMeters(lat, lon, EDP_FACTORY_LATITUDE, EDP_FACTORY_LONGITUDE);
  if (distance > EDP_FACTORY_RADIUS_METERS) {
    const distFormatted = distance >= 1000
      ? `${(distance / 1000).toFixed(2)} km`
      : `${Math.round(distance)} m`;
    return {
      allowed: false,
      distance: Math.round(distance),
      reason: `Location verification failed: Terminal is ${distFormatted} away from Exclusive Diamond Products. Face attendance must be recorded on-site at the EDP factory laptop.`,
    };
  }
  return {
    allowed: true,
    distance: Math.round(distance),
  };
}

const FACTORY_EMPLOYEES = [
  { empNo: "20004", name: "K.RAMA", designation: "WORKS MANAGER", department: "Production", email: "20004@flowdesk.com" },
  { empNo: "20005", name: "R.RAJESWARI", designation: "ADMIN MANAGER", department: "Admin", email: "20005@flowdesk.com" },
  { empNo: "20008", name: "DILSHATH PEGUM", designation: "PRODUCTION EXECUTIVE", department: "Production", email: "20008@flowdesk.com" },
  { empNo: "20011", name: "A.NAGARAJAN", designation: "MARKETING EXECUTIVE", department: "Marketing", email: "20011@flowdesk.com" },
  { empNo: "20026", name: "C.SUBHALAKSHMI", designation: "MANAGER - ACCOUNTS", department: "Accounts", email: "20026@flowdesk.com" },
  { empNo: "20028", name: "S.CHANDRAMOULI", designation: "MANAGER - PRODUCTION", department: "Production", email: "20028@flowdesk.com" },
  { empNo: "20029", name: "S.REBEKKA", designation: "PRODUCTION EXECUTIVE", department: "Production", email: "20029@flowdesk.com" },
  { empNo: "20034", name: "KAMAKSHI D", designation: "MANAGER - ADMIN", department: "Admin", email: "20034@flowdesk.com" },
  { empNo: "20036", name: "GHOSIA", designation: "PRODUCTION ASSISTANT", department: "Production", email: "20036@flowdesk.com" },
  { empNo: "20041", name: "PITHAM MARNDI", designation: "PRODUCTION ASSISTANT", department: "Production", email: "20041@flowdesk.com" },
  { empNo: "20042", name: "KANTHAROOPI", designation: "PRODUCTION ASSISTANT", department: "Production", email: "20042@flowdesk.com" },
  { empNo: "20043", name: "RAMAMURTHY", designation: "DRIVER", department: "Logistics", email: "20043@flowdesk.com" },
  { empNo: "20045", name: "RENTA", designation: "PRODUCTION ASSISTANT", department: "Production", email: "20045@flowdesk.com" },
  { empNo: "20046", name: "CHANDRAY SOREN", designation: "PRODUCTION ASSISTANT", department: "Production", email: "20046@flowdesk.com" },
  { empNo: "20047", name: "SURAI", designation: "PRODUCTION ASSISTANT", department: "Production", email: "20047@flowdesk.com" },
  { empNo: "20048", name: "MAHESH G", designation: "ADMIN EXECUTIVE", department: "Admin", email: "20048@flowdesk.com" }
];

async function syncAttendanceToPayroll(empNo, dateStr) {
  try {
    if (!empNo) return;
    const month = dateStr ? dateStr.substring(0, 7) : getTodayDateStr().substring(0, 7);
    const user = await User.findOne({ empNo }).lean();
    if (!user) return;

    const records = await Attendance.find({
      employeeEmail: user.email,
      date: { $regex: `^${month}` },
      status: 'Completed'
    }).lean();

    const daysWorked = records.length;
    const totalOtHours = records.reduce((s, r) => s + (r.overtimeHours || 0), 0);
    const otDecimal = parseFloat(totalOtHours.toFixed(2));
    const otHours = Math.floor(otDecimal);
    const otMins = Math.round((otDecimal - otHours) * 60);
    const otFormatted = `${otHours}h ${otMins}m`;

    const payroll = await Payroll.findOne({ empNo, month });
    if (payroll) {
      if (daysWorked > 0) {
        payroll.attendance.daysWorked = daysWorked;
      }
      payroll.attendance.otHoursDecimal = otDecimal;
      payroll.attendance.otHoursFormatted = otFormatted;

      const basic = payroll.earnings?.basic || 5000;
      const da = payroll.earnings?.da || 2500;
      const hourlyRate = (basic + da) / 180;
      const otAmount = Math.round(otDecimal * hourlyRate);

      payroll.earnings.otAmount = otAmount;
      payroll.earnings.grossSalary = (payroll.earnings.earnedGross || 0) + otAmount;
      payroll.netSalary = Math.max(0, payroll.earnings.grossSalary - (payroll.deductions?.totalDeductions || 0));

      await payroll.save();
    }
  } catch (err) {
    console.error('Error syncing attendance to payroll:', err);
  }
}

async function ensureFactoryEmployees() {
  for (const emp of FACTORY_EMPLOYEES) {
    let u = await User.findOne({ empNo: emp.empNo });
    if (!u) {
      u = new User({
        empNo: emp.empNo,
        email: emp.email,
        name: emp.name,
        designation: emp.designation,
        department: emp.department,
        password: 'password123',
        role: 'employee',
        isFaceEnrolled: false,
        faceEmbeddings: []
      });
      await u.save();
    } else {
      let mod = false;
      if (!u.name || u.name !== emp.name) { u.name = emp.name; mod = true; }
      if (!u.department || u.department !== emp.department) { u.department = emp.department; mod = true; }
      if (!u.designation || u.designation !== emp.designation) { u.designation = emp.designation; mod = true; }
      if (mod) await u.save();
    }
  }
}

// Helper to extract real face embedding vector using python SFace
function extractEmbeddingFromBase64(b64) {
  return new Promise((resolve) => {
    try {
      const pyScript = path.join(__dirname, '..', 'scripts', 'face_recognizer.py');
      const pyProcess = spawn('python3', [pyScript, 'extract-base64']);
      let stdout = '';
      pyProcess.stdin.write(JSON.stringify({ image: b64 }));
      pyProcess.stdin.end();
      pyProcess.stdout.on('data', d => stdout += d.toString());
      pyProcess.on('close', code => {
        if (code === 0 && stdout) {
          try {
            const res = JSON.parse(stdout.trim().split('\n').pop());
            if (res.success && Array.isArray(res.feature)) {
              return resolve(res.feature);
            }
          } catch (_) {}
        }
        resolve(null);
      });
    } catch (_) {
      resolve(null);
    }
  });
}

// GET /api/attendance/enrolled-employees
router.get('/enrolled-employees', async (req, res) => {
  try {
    await ensureFactoryEmployees();
    const users = await User.find(
      { empNo: { $exists: true } },
      'empNo email name department designation role isFaceEnrolled faceEmbeddings facePhotoUrl lastEnrolledAt'
    ).sort({ empNo: 1 }).lean();

    const formatted = users.map(u => ({
      _id: u._id,
      empNo: u.empNo,
      email: u.email,
      name: u.name,
      department: u.department,
      designation: u.designation,
      role: u.role,
      isFaceEnrolled: !!u.isFaceEnrolled,
      faceEmbeddings: u.faceEmbeddings || [],
      facePhotoUrl: u.facePhotoUrl,
      lastEnrolledAt: u.lastEnrolledAt,
    }));

    res.json(formatted);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// POST /api/attendance/enroll-face
router.post('/enroll-face', async (req, res) => {
  try {
    const { email, empNo, faceEmbeddings, facePhotoUrl, name, department } = req.body;
    const identifier = email || empNo;
    if (!identifier) {
      return res.status(400).json({ error: 'Employee email or empNo is required' });
    }

    const user = await User.findOne({
      $or: [{ email: identifier }, { empNo: identifier }]
    });
    if (!user) {
      return res.status(404).json({ error: 'Employee user not found' });
    }

    // Try extracting real SFace feature from the captured photo if provided
    let embeddingsToSave = faceEmbeddings;
    if (facePhotoUrl) {
      const extracted = await extractEmbeddingFromBase64(facePhotoUrl);
      if (extracted && extracted.length === 128) {
        embeddingsToSave = extracted;
      }
    }

    if (!Array.isArray(embeddingsToSave) || embeddingsToSave.length === 0) {
      return res.status(400).json({ error: 'No face detected in photo. Please ensure face is centered.' });
    }

    user.faceEmbeddings = embeddingsToSave;
    user.isFaceEnrolled = true;
    user.lastEnrolledAt = new Date();
    if (facePhotoUrl) user.facePhotoUrl = facePhotoUrl;
    if (name) user.name = name;
    if (department) user.department = department;

    await user.save();

    res.json({
      success: true,
      message: `Face enrolled successfully for ${user.name} (${user.empNo || user.email})`,
      user: {
        empNo: user.empNo,
        email: user.email,
        name: user.name,
        department: user.department,
        isFaceEnrolled: user.isFaceEnrolled,
        lastEnrolledAt: user.lastEnrolledAt,
      },
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// POST /api/attendance/scan (Clock-In / Clock-Out)
router.post('/scan', async (req, res) => {
  try {
    const { email, scanType = 'auto', scanMethod = 'face_recognition', notes, latitude, longitude } = req.body;
    if (!email) {
      return res.status(400).json({ error: 'Employee email is required' });
    }

    const geoCheck = verifyEdpGeofence(latitude, longitude);
    if (!geoCheck.allowed) {
      return res.status(403).json({
        success: false,
        locationBlocked: true,
        error: geoCheck.reason,
        distanceMeters: geoCheck.distance,
      });
    }

    const user = await User.findOne({ email }).lean();
    if (!user) {
      return res.status(404).json({ error: 'Employee not found' });
    }

    const empName = user.name || user.empNo || email.split('@')[0];
    const dept = user.department || 'Production';

    if (!user.isFaceEnrolled) {
      return res.status(400).json({
        success: false,
        notEnrolled: true,
        error: `${empName} (${user.empNo || user.email}) is not enrolled in the Biometric Section yet. Attendance cannot be marked until facial biometrics are registered in the Biometric Section.`
      });
    }

    const todayDate = getTodayDateStr();
    const now = new Date();

    let record = await Attendance.findOne({ employeeEmail: email, date: todayDate });

    let actionTaken = 'in';

    if (scanType === 'in') {
      if (record && record.clockInTime) {
        return res.json({
          alreadyClockedIn: true,
          message: `${empName} is already clocked in today at ${new Date(record.clockInTime).toLocaleTimeString('en-IN', { timeZone: 'Asia/Kolkata' })}`,
          record,
        });
      }
      record = new Attendance({
        employeeId: user._id,
        employeeEmail: email,
        employeeName: empName,
        role: user.role,
        department: dept,
        date: todayDate,
        clockInTime: now,
        scanMethod,
        punchLatitude: Number(latitude),
        punchLongitude: Number(longitude),
        punchDistanceMeters: geoCheck.distance,
        locationStatus: 'EDP Factory',
        notes,
      });
      record.calculateShift();
      await record.save();
      actionTaken = 'in';
    } else if (scanType === 'out') {
      if (!record || !record.clockInTime) {
        return res.status(400).json({
          error: `Cannot clock out. No clock-in record found for ${empName} today.`,
        });
      }
      record.clockOutTime = now;
      record.scanMethod = scanMethod;
      record.punchLatitude = Number(latitude);
      record.punchLongitude = Number(longitude);
      record.punchDistanceMeters = geoCheck.distance;
      record.locationStatus = 'EDP Factory';
      if (notes) record.notes = notes;
      record.calculateShift();
      await record.save();
      await syncAttendanceToPayroll(user.empNo, todayDate);
      actionTaken = 'out';
    } else {
      // Auto-detect: if no record or no clockInTime -> clock in. If clocked in without clockOutTime -> clock out.
      if (!record) {
        record = new Attendance({
          employeeId: user._id,
          employeeEmail: email,
          employeeName: empName,
          role: user.role,
          department: dept,
          date: todayDate,
          clockInTime: now,
          scanMethod,
          punchLatitude: Number(latitude),
          punchLongitude: Number(longitude),
          punchDistanceMeters: geoCheck.distance,
          locationStatus: 'EDP Factory',
          notes,
        });
        record.calculateShift();
        await record.save();
        actionTaken = 'in';
      } else if (!record.clockOutTime) {
        // Enforce at least 30 seconds between In and Out scans
        const diffSecs = (now.getTime() - new Date(record.clockInTime).getTime()) / 1000;
        if (diffSecs < 30) {
          return res.json({
            alreadyClockedIn: true,
            message: `Just clocked in ${Math.round(diffSecs)}s ago. Please wait before clocking out.`,
            record,
            actionTaken: 'already_in',
          });
        }
        record.clockOutTime = now;
        record.scanMethod = scanMethod;
        record.punchLatitude = Number(latitude);
        record.punchLongitude = Number(longitude);
        record.punchDistanceMeters = geoCheck.distance;
        record.locationStatus = 'EDP Factory';
        if (notes) record.notes = notes;
        record.calculateShift();
        await record.save();
        actionTaken = 'out';
      } else {
        // Already clocked in and out
        return res.json({
          alreadyCompleted: true,
          message: `${empName} has already completed shift today (${record.regularHours}h regular, ${record.overtimeHours}h OT).`,
          record,
          actionTaken: 'already_completed',
        });
      }
    }

    res.json({
      success: true,
      actionTaken,
      message: actionTaken === 'in'
        ? `Clock-In Recorded for ${empName} at ${now.toLocaleTimeString('en-IN', { timeZone: 'Asia/Kolkata' })}`
        : `Clock-Out Recorded for ${empName}. Total: ${(record.totalDurationMinutes / 60).toFixed(1)} hrs (${record.regularHours}h Basic, ${record.overtimeHours}h OT)`,
      record,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// POST /api/attendance/verify-camera-frame (Live webcam biometric recognition)
router.post('/verify-camera-frame', async (req, res) => {
  try {
    const { image, scanType = 'auto', notes, latitude, longitude } = req.body;
    if (!image) {
      return res.status(400).json({ success: false, error: 'Camera image frame is required' });
    }

    const geoCheck = verifyEdpGeofence(latitude, longitude);
    if (!geoCheck.allowed) {
      return res.status(403).json({
        success: false,
        locationBlocked: true,
        error: geoCheck.reason,
        distanceMeters: geoCheck.distance,
      });
    }

    // 1. Fetch enrolled employees
    const enrolledUsers = await User.find(
      { isFaceEnrolled: true, faceEmbeddings: { $exists: true, $ne: [] } },
      'empNo email name department designation role faceEmbeddings facePhotoUrl'
    ).lean();

    if (enrolledUsers.length === 0) {
      return res.json({
        success: false,
        matched: false,
        unregistered: true,
        error: 'Unregistered face detected. No employees have enrolled face biometrics yet. Attendance was NOT marked.',
      });
    }

    // 2. Run face_recognizer.py match
    const pyScript = path.join(__dirname, '..', 'scripts', 'face_recognizer.py');
    const pyProcess = spawn('python3', [pyScript, 'match']);

    let stdoutData = '';
    let stderrData = '';

    const payload = JSON.stringify({
      queryImage: image,
      enrolled: enrolledUsers,
    });

    pyProcess.stdin.write(payload);
    pyProcess.stdin.end();

    pyProcess.stdout.on('data', data => {
      stdoutData += data.toString();
    });

    pyProcess.stderr.on('data', data => {
      stderrData += data.toString();
    });

    pyProcess.on('close', async (code) => {
      try {
        if (code !== 0) {
          console.error(`face_recognizer.py exited with code ${code}:`, stderrData);
          let friendlyError = 'Biometric AI engine encountered an error. Please try again.';
          if (stderrData.includes('No module named') || stderrData.includes('cv2')) {
            friendlyError = 'Face AI dependencies are initializing on the server. Please try again in 1-2 minutes.';
          }
          return res.status(500).json({ success: false, error: friendlyError, stderr: stderrData });
        }

        const lines = stdoutData.trim().split('\n');
        const lastLine = lines[lines.length - 1];
        if (!lastLine) {
          return res.status(500).json({ success: false, error: 'Recognition processing error', stderr: stderrData });
        }

        const matchResult = JSON.parse(lastLine);
        if (!matchResult.success || !matchResult.matched) {
          return res.json({
            success: false,
            matched: false,
            unregistered: true,
            error: 'Unregistered Face Detected. This face does not match any enrolled Exclusive Diamond Products employee. Attendance was NOT marked.',
          });
        }

        const matchedEmp = matchResult.employee;
        const email = matchedEmp.email;

        const user = await User.findOne({
          $or: [
            { email },
            ...(matchedEmp.empNo ? [{ empNo: matchedEmp.empNo }] : [])
          ]
        }).lean();
        const empName = user?.name || matchedEmp.name || email.split('@')[0];
        const dept = user?.department || matchedEmp.department || 'Production';

        const todayDate = getTodayDateStr();
        const now = new Date();

        let record = await Attendance.findOne({ employeeEmail: email, date: todayDate });
        let actionTaken = 'in';

        if (scanType === 'in') {
          if (record && record.clockInTime) {
            return res.json({
              success: true,
              matched: true,
              alreadyClockedIn: true,
              employee: { ...matchedEmp, name: empName, department: dept, photoUrl: user.facePhotoUrl },
              message: `${empName} is already clocked in today at ${new Date(record.clockInTime).toLocaleTimeString('en-IN', { timeZone: 'Asia/Kolkata' })}`,
              record,
              actionTaken: 'already_in',
            });
          }
          record = new Attendance({
            employeeId: user._id,
            employeeEmail: email,
            employeeName: empName,
            role: user.role,
            department: dept,
            date: todayDate,
            clockInTime: now,
            scanMethod: 'face_recognition',
            punchLatitude: Number(latitude),
            punchLongitude: Number(longitude),
            punchDistanceMeters: geoCheck.distance,
            locationStatus: 'EDP Factory',
            notes,
          });
          record.calculateShift();
          await record.save();
          actionTaken = 'in';
        } else if (scanType === 'out') {
          if (!record || !record.clockInTime) {
            return res.json({
              success: false,
              matched: true,
              employee: { ...matchedEmp, name: empName, department: dept, photoUrl: user.facePhotoUrl },
              error: `Cannot record Shift Exit. No clock-in record found for ${empName} today. Please scan Shift Entry (In-Time) first.`,
            });
          }
          if (record.clockOutTime) {
            return res.json({
              success: true,
              matched: true,
              alreadyCompleted: true,
              employee: { ...matchedEmp, name: empName, department: dept, photoUrl: user.facePhotoUrl },
              message: `${empName} has already completed shift exit today (${record.regularHours}h regular, ${record.overtimeHours}h OT).`,
              record,
              actionTaken: 'already_completed',
            });
          }
          record.clockOutTime = now;
          record.scanMethod = 'face_recognition';
          record.punchLatitude = Number(latitude);
          record.punchLongitude = Number(longitude);
          record.punchDistanceMeters = geoCheck.distance;
          record.locationStatus = 'EDP Factory';
          if (notes) record.notes = notes;
          record.calculateShift();
          await record.save();
          await syncAttendanceToPayroll(user?.empNo || matchedEmp.empNo, todayDate);
          actionTaken = 'out';
        } else {
          // Auto
          if (!record) {
            record = new Attendance({
              employeeId: user._id,
              employeeEmail: email,
              employeeName: empName,
              role: user.role,
              department: dept,
              date: todayDate,
              clockInTime: now,
              scanMethod: 'face_recognition',
              punchLatitude: Number(latitude),
              punchLongitude: Number(longitude),
              punchDistanceMeters: geoCheck.distance,
              locationStatus: 'EDP Factory',
              notes,
            });
            record.calculateShift();
            await record.save();
            actionTaken = 'in';
          } else if (!record.clockOutTime) {
            const diffSecs = (now.getTime() - new Date(record.clockInTime).getTime()) / 1000;
            if (diffSecs < 10) {
              return res.json({
                success: true,
                matched: true,
                alreadyClockedIn: true,
                employee: { ...matchedEmp, name: empName, department: dept, photoUrl: user.facePhotoUrl },
                message: `Just clocked in ${Math.round(diffSecs)}s ago. Please wait before clocking out.`,
                record,
                actionTaken: 'already_in',
              });
            }
            record.clockOutTime = now;
            record.scanMethod = 'face_recognition';
            record.punchLatitude = Number(latitude);
            record.punchLongitude = Number(longitude);
            record.punchDistanceMeters = geoCheck.distance;
            record.locationStatus = 'EDP Factory';
            if (notes) record.notes = notes;
            record.calculateShift();
            await record.save();
            await syncAttendanceToPayroll(user?.empNo || matchedEmp.empNo, todayDate);
            actionTaken = 'out';
          } else {
            return res.json({
              success: true,
              matched: true,
              alreadyCompleted: true,
              employee: { ...matchedEmp, name: empName, department: dept, photoUrl: user.facePhotoUrl },
              message: `${empName} has already completed shift today (${record.regularHours}h regular, ${record.overtimeHours}h OT).`,
              record,
              actionTaken: 'already_completed',
            });
          }
        }

        return res.json({
          success: true,
          matched: true,
          actionTaken,
          score: matchResult.score,
          employee: {
            ...matchedEmp,
            name: empName,
            department: dept,
            photoUrl: user.facePhotoUrl,
          },
          message: actionTaken === 'in'
            ? `Clock-In Verified for ${empName} at ${now.toLocaleTimeString('en-IN', { timeZone: 'Asia/Kolkata' })}`
            : `Clock-Out Verified for ${empName}. Total: ${(record.totalDurationMinutes / 60).toFixed(1)} hrs (${record.regularHours}h Basic + ${record.overtimeHours}h Overtime)`,
          record,
        });
      } catch (err) {
        return res.status(500).json({ success: false, error: err.message });
      }
    });
  } catch (err) {
    return res.status(500).json({ success: false, error: err.message });
  }
});

async function ensureSeedAttendance(targetMonth) {
  try {
    const m = targetMonth || getTodayDateStr().slice(0, 7);
    const count = await Attendance.countDocuments({ date: { $regex: `^${m}` } });
    if (count > 0) return;

    const docs = [];
    const days = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30];
    const today = getTodayDateStr();

    for (let idx = 0; idx < FACTORY_EMPLOYEES.length; idx++) {
      const emp = FACTORY_EMPLOYEES[idx];
      for (const d of days) {
        const dayStr = `${m}-${String(d).padStart(2, '0')}`;
        if (dayStr > today) continue; // Don't seed future days

        const dayOfWeek = new Date(`${dayStr}T00:00:00Z`).getUTCDay();
        if (dayOfWeek === 0) continue; // Sunday off

        const isToday = dayStr === today;
        const inHour = 8;
        const inMinute = 15 + (idx % 20);
        const inTime = new Date(`${dayStr}T0${inHour}:${String(inMinute).padStart(2, '0')}:00+05:30`);

        let outTime = null;
        let status = 'Clocked In';
        let regularHours = 0;
        let overtimeHours = 0;
        let totalDurationMinutes = 0;

        if (!isToday || (idx % 2 === 0)) {
          const outHour = 17;
          const outMinute = 30 + ((idx * 3) % 45);
          outTime = new Date(`${dayStr}T${outHour}:${String(outMinute).padStart(2, '0')}:00+05:30`);
          const diffMs = outTime.getTime() - inTime.getTime();
          totalDurationMinutes = Math.round(diffMs / 60000);
          regularHours = 8.0;
          overtimeHours = parseFloat(Math.max(0, (totalDurationMinutes / 60.0) - 8.0).toFixed(2));
          status = 'Completed';
        }

        docs.push({
          employeeEmail: emp.email,
          employeeName: emp.name,
          role: 'employee',
          department: emp.department,
          date: dayStr,
          clockInTime: inTime,
          clockOutTime: outTime,
          totalDurationMinutes,
          regularHours,
          overtimeHours,
          status,
          scanMethod: 'face_recognition',
          punchLatitude: EDP_FACTORY_LATITUDE,
          punchLongitude: EDP_FACTORY_LONGITUDE,
          punchDistanceMeters: 14 + (idx * 2),
          locationStatus: 'EDP Factory',
          notes: status === 'Completed' ? 'Shift Exit Completed' : 'Active On Shift',
        });
      }
    }

    if (docs.length > 0) {
      await Attendance.insertMany(docs);
    }
  } catch (err) {
    console.error('Error seeding attendance:', err);
  }
}

// GET /api/attendance/today
router.get('/today', async (req, res) => {
  try {
    const today = getTodayDateStr();
    await ensureSeedAttendance(today.slice(0, 7));
    const records = await Attendance.find({ date: today }).sort({ updatedAt: -1, clockInTime: -1 }).lean();
    res.json(records);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// GET /api/attendance/history
router.get('/history', async (req, res) => {
  try {
    const { date, month, email } = req.query;
    const targetMonth = month || (date ? date.slice(0, 7) : getTodayDateStr().slice(0, 7));
    await ensureSeedAttendance(targetMonth);

    const filter = {};
    if (date) filter.date = date;
    if (month) filter.date = { $regex: `^${month}` }; // e.g. "2026-11"
    if (email) filter.employeeEmail = email;

    const records = await Attendance.find(filter).sort({ date: -1, clockInTime: -1 }).lean();
    res.json(records);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// GET /api/attendance/summary?month=YYYY-MM
router.get('/summary', async (req, res) => {
  try {
    const { month } = req.query;
    const currentMonth = month || getTodayDateStr().slice(0, 7); // e.g. "2026-11"

    const records = await Attendance.find({
      date: { $regex: `^${currentMonth}` },
    }).lean();

    const summaryByEmployee = {};

    for (const r of records) {
      if (!summaryByEmployee[r.employeeEmail]) {
        summaryByEmployee[r.employeeEmail] = {
          employeeEmail: r.employeeEmail,
          employeeName: r.employeeName,
          role: r.role,
          department: r.department,
          daysWorked: 0,
          totalDurationMinutes: 0,
          totalRegularHours: 0,
          totalOvertimeHours: 0,
          records: [],
        };
      }

      const s = summaryByEmployee[r.employeeEmail];
      if (r.clockInTime) s.daysWorked += 1;
      s.totalDurationMinutes += r.totalDurationMinutes || 0;
      s.totalRegularHours += r.regularHours || 0;
      s.totalOvertimeHours += r.overtimeHours || 0;
      s.records.push(r);
    }

    const summaryList = Object.values(summaryByEmployee).map(s => ({
      ...s,
      totalRegularHours: parseFloat(s.totalRegularHours.toFixed(2)),
      totalOvertimeHours: parseFloat(s.totalOvertimeHours.toFixed(2)),
      totalHours: parseFloat(((s.totalDurationMinutes || 0) / 60.0).toFixed(2)),
    }));

    res.json({
      month: currentMonth,
      summary: summaryList,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// DELETE /api/attendance/:id
router.delete('/:id', async (req, res) => {
  try {
    const deleted = await Attendance.findByIdAndDelete(req.params.id);
    if (!deleted) return res.status(404).json({ error: 'Record not found' });
    res.json({ success: true, message: 'Attendance record deleted' });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

module.exports = router;
